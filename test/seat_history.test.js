const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { PGlite } = require('@electric-sql/pglite');
const { parseSeats, collectLocation } = require('../server/seat_collector');
const { summarize, createHandler } = require('../server/seat_history_handler');

function table(rows) {
  return `<table><tr>${['열람실명', '전체좌석', '사용좌석', '잔여좌석', '이용률'].map(x => `<td class="table_title">${x}</td>`).join('')}</tr>${rows.map(row => `<tr>${row.map(x => `<td>${x}</td>`).join('')}</tr>`).join('')}</table>`;
}
test('parser extracts rooms and rejects inconsistent counts', () => {
  assert.deepEqual(parseSeats(table([['노트북', '80', '48', '32', '60%'], ['계', '80', '48', '32', '60%']])), [{ name: '노트북', total: 80, used: 48, available: 32 }]);
  assert.throws(() => parseSeats(table([['노트북', '80', '48', '33', '60%']])));
  assert.throws(() => parseSeats('<html></html>'));
});
test('summaries use observed snapshots and exclude incomplete hours and stale deltas', () => {
  const now = new Date('2026-11-01T05:00:00Z');
  const rows = [[60, 40], [45, 43], [30, 46], [15, 49], [0, 52]].map(([minutes, used], i) => ({ room_name: '노트북', observed_at: new Date(now.getTime() - minutes * 60000 + i * 1000), total: 80, used, available: 80 - used }));
  const queriedAt = new Date(now.getTime() + 14 * 60000);
  const data = summarize(rows, queriedAt)['노트북'];
  assert.equal(data.delta, -6);
  assert.equal(data.hours[13].count, 4);
  assert.equal(data.hours[13].rate, 56);
  assert.equal(data.recent.length, 3);
  assert.equal(data.hours[14].partial, true);
  assert.equal(summarize(rows, new Date(now.getTime() + 21 * 60000))['노트북'].delta, null);
  assert.equal(summarize(rows.slice(0, 2), now)['노트북'].hours[13].rate, null);
});
test('history API validates inputs and isolates database failures', async () => {
  const handler = createHandler({ query: () => { throw new Error('secret'); } });
  const response = () => ({ headers: {}, setHeader(k, v) { this.headers[k] = v; }, end(body) { this.body = JSON.parse(body); } });
  let res = response();
  await handler({ method: 'GET', url: '/api/seat-history?location=bad' }, res);
  assert.equal(res.statusCode, 400);
  res = response();
  await handler({ method: 'GET', url: '/api/seat-history?location=tBuilding' }, res);
  assert.equal(res.statusCode, 503);
  assert.equal(res.body.error, 'HISTORY_UNAVAILABLE');
});
test('history schema persists observations and rejects duplicate slots', async () => {
  const db = new PGlite();
  try {
    await db.exec(fs.readFileSync('migrations/003_seat_history.sql', 'utf8'));
    await db.query(`INSERT INTO seat_rooms (location, current_name) VALUES ('tBuilding', '노트북')`);
    await db.query(`INSERT INTO seat_observations (room_id, location, room_name, slot_at, observed_at, total, used, available)
      VALUES (1, 'tBuilding', '노트북', '2026-11-01T05:00Z', '2026-11-01T05:00Z', 80, 48, 32)`);
    await db.query(`INSERT INTO seat_observations (room_id, location, room_name, slot_at, observed_at, total, used, available)
      VALUES (1, 'tBuilding', '노트북', '2026-11-01T05:00Z', '2026-11-01T05:01Z', 80, 50, 30)
      ON CONFLICT (room_id, slot_at) DO NOTHING`);
    const result = await db.query('SELECT available FROM seat_observations');
    assert.deepEqual(result.rows, [{ available: 32 }]);
    await assert.rejects(db.query(`INSERT INTO seat_observations (room_id, location, room_name, slot_at, observed_at, total, used, available)
      VALUES (1, 'tBuilding', '노트북', '2026-11-01T05:05Z', '2026-11-01T05:05Z', 80, 81, 0)`));
  } finally { await db.close(); }
});
test('collector writes an actual parsed response and API reads it', async () => {
  const db = new PGlite();
  try {
    await db.exec(fs.readFileSync('migrations/003_seat_history.sql', 'utf8'));
    function sql(parts, ...values) {
      const text = parts.reduce((out, part, index) => out + part + (index < values.length ? `$${index + 1}` : ''), '');
      return { text, values, then(resolve, reject) { return db.query(text, values).then(result => result.rows).then(resolve, reject); } };
    }
    sql.transaction = statements => db.transaction(async tx => {
      for (const statement of statements) await tx.query(statement.text, statement.values);
    });
    const html = table([['노트북', '80', '48', '32', '60%']]).replace(/[^\x00-\x7f]/g, ch => `&#${ch.charCodeAt(0)};`);
    const bytes = new TextEncoder().encode(html);
    const fetcher = async () => ({ ok: true, arrayBuffer: async () => bytes.buffer });
    const now = new Date();
    await collectLocation('tBuilding', 'http://example.invalid/', now, sql, fetcher);
    await collectLocation('tBuilding', 'http://example.invalid/', now, sql, fetcher);
    const result = await db.query('SELECT total, used, available FROM seat_observations');
    assert.deepEqual(result.rows, [{ total: 80, used: 48, available: 32 }]);
    const handler = createHandler({ query: sql, clock: () => new Date(Date.now() + 1000) });
    const res = { setHeader() {}, end(body) { this.body = JSON.parse(body); } };
    await handler({ method: 'GET', url: '/api/seat-history?location=tBuilding' }, res);
    assert.equal(res.statusCode, 200);
    assert.equal(res.body.rooms['노트북'].recent[0].available, 32);
  } finally { await db.close(); }
});
