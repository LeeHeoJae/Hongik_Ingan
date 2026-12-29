const { campusDay, validDate } = require('./meal_vote_identity');
const { createHash } = require('node:crypto');
const { fetchLunchPoll } = require('./meal_choice_feed');

function send(res, status, data, cache = 'no-store') {
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Cache-Control', cache === 'no-store' ? 'private, no-store' : 'public, max-age=0, must-revalidate');
  res.setHeader('Vercel-CDN-Cache-Control', cache);
  res.end(JSON.stringify(data));
}

async function readBody(req) {
  const mediaType = String(req.headers['content-type'] || '').split(';', 1)[0].trim().toLowerCase();
  if (mediaType !== 'application/json') throw new Error('INVALID_BODY');
  let body;
  try {
    body = req.body;
  } catch {
    throw new Error('INVALID_BODY');
  }
  if (body === undefined) {
    const chunks = [];
    let size = 0;
    for await (const chunk of req) {
      const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
      size += buffer.length;
      if (size > 2048) throw new Error('INVALID_BODY');
      chunks.push(buffer);
    }
    body = Buffer.concat(chunks).toString('utf8');
  }
  if (Buffer.byteLength(typeof body === 'string' ? body : JSON.stringify(body)) > 2048) throw new Error('INVALID_BODY');
  return typeof body === 'string' ? JSON.parse(body) : body;
}

function createHandler({ repository, fetchPoll = fetchLunchPoll, clock = () => new Date(), env = process.env } = {}) {
  const syncInFlight = new Map();
  return async function handle(req, res) {
    try {
      if (!['GET', 'PUT'].includes(req.method)) {
        res.setHeader('Allow', 'GET, PUT');
        return send(res, 405, { error: 'METHOD_NOT_ALLOWED' });
      }
      const url = new URL(req.url, 'https://localhost');
      const writing = req.method === 'PUT';
      const personal = writing || url.searchParams.get('mine') === '1';
      const body = writing ? await readBody(req) : null;
      const date = writing ? body?.date : url.searchParams.get('date');
      if (!validDate(date, clock())) return send(res, 400, { error: 'INVALID_DATE' });
      const token = personal ? req.headers['x-vote-token'] : null;
      if (personal && (typeof token !== 'string' || !/^[a-f0-9]{64}$/.test(token))) {
        return send(res, 401, { error: 'AUTHENTICATION_REQUIRED' });
      }
      const key = personal ? createHash('sha256').update(token).digest('hex') : null;
      const requestedId = writing ? body?.id : url.searchParams.get('id');
      if (personal && !/^[a-f0-9]{64}$/.test(requestedId || '')) {
        return send(res, 400, { error: 'INVALID_VOTE' });
      }
      if (writing) {
        const now = clock();
        if (date < campusDay(now)) {
          return send(res, 409, { error: 'VOTING_CLOSED' });
        }
        if (!/^[a-f0-9]{64}$/.test(body?.id || '') || ![null, 'A', 'B'].includes(body?.choice)) {
          return send(res, 400, { error: 'INVALID_VOTE' });
        }
      }
      const repo = repository || require('./meal_choice_repository').createRepository(env);
      let poll;
      if (!personal || writing) {
        const stored = await repo.day(date);
        const synced = stored.syncedAt;
        poll = stored.poll;
        const age = synced ? clock() - new Date(synced) : Infinity;
        const final = date < campusDay(clock()) && synced;
        if (!final && !(age >= 0 && age < 300000)) {
          try {
            let syncing = syncInFlight.get(date);
            if (!syncing) {
              syncing = (async () => {
                const menu = await fetchPoll(date);
                await repo.sync(date, menu);
              })().finally(() => {
                if (syncInFlight.get(date) === syncing) {
                  syncInFlight.delete(date);
                }
              });
              syncInFlight.set(date, syncing);
            }
            await syncing;
          } catch (error) {
            // Keep stored results readable, but never accept an unverified write.
            if (!writing) {
              const { poll: previous } = await repo.day(date);
              // Share the stale copy so clients do not each wait for the failing feed.
              if (previous) return send(res, 200, {
                date, poll: { ...previous, menuStale: true }
              }, url.searchParams.get('fresh') === '1'
                ? 'no-store'
                : 'public, s-maxage=30, stale-while-revalidate=120');
            }
            throw error;
          }
          ({ poll } = await repo.day(date));
        }
      }
      if (personal && !writing) {
        const result = await repo.personalPoll(date, requestedId, key);
        if (!result) return send(res, 409, { error: 'MENU_UNAVAILABLE' });
        return send(res, 200, result);
      }
      if (writing) {
        if (poll?.id !== body.id) return send(res, 409, { error: 'MENU_UNAVAILABLE' });
        return send(res, 200, await repo.vote(poll.id, key, body.choice));
      }
      if (url.searchParams.get('fresh') === '1') return send(res, 200, { date, poll });
      return send(res, 200, { date, poll }, `public, s-maxage=${date < campusDay(clock()) ? 3600 : 30}, stale-while-revalidate=30`);
    } catch (error) {
      const message = error?.message || '';
      if (message === 'AUTHENTICATION_REQUIRED') return send(res, 401, { error: message });
      if (error instanceof SyntaxError || message === 'INVALID_BODY') return send(res, 400, { error: 'INVALID_BODY' });
      for (const code of ['VOTING_CLOSED', 'MENU_UNAVAILABLE']) {
        if (message.includes(code)) return send(res, 409, { error: code });
      }
      console.error('[meal-choice] error:', error?.code || error?.name || 'Error', message);
      return send(res, 503, { error: 'VOTING_UNAVAILABLE' });
    }
  };
}
module.exports = { createHandler };
