const locations = new Set(['studentHall', 'tBuilding', 'rBuilding']);
const KST = 9 * 3600000;
// 15분 수집 주기에 수집 지연 여유 5분을 더한 값
const maxGapMs = 20 * 60000;
const slotMs = 30 * 60000;
// 주말 10일을 채우려면 5주가 필요하다.
const lookbackMs = 36 * 86400000;
const fullRate = 80;
const forecastSteps = 12; // 30분 간격으로 6시간
const usualDays = 10;
const minSamples = 3;
const usualMargin = 10;
const chartStart = 18; // 09시. 슬롯은 30분 단위다.
const chartEnd = 48; // 24시

const mean = values => values.reduce((sum, value) => sum + value, 0) / values.length;
const weightedMean = pairs => {
  const totalWeight = pairs.reduce((sum, [, weight]) => sum + weight, 0);
  return pairs.reduce((sum, [value, weight]) => sum + value * weight, 0) / totalWeight;
};
const weekendDay = day => [0, 6].includes((day + 4) % 7); // 1970-01-01은 목요일
const slotAt = time => Math.floor((time + KST) / slotMs);

// 같은 요일 유형(평일·주말)의 최근 10일.
function similarDays(rates, today) {
  return [...new Set([...rates.keys()].map(slot => Math.floor(slot / 48)))]
    .filter(day => day < today && weekendDay(day) === weekendDay(today))
    .sort((a, b) => b - a).slice(0, usualDays);
}

function usualRate(rates, days, slotOfDay) {
  const values = days.map(day => rates.get(day * 48 + slotOfDay)).filter(value => value !== undefined);
  return values.length >= minSamples ? mean(values) : null;
}

// 최근 같은 유형의 날(최근 5일 2배, 이전 5일 1배)에 나타난 가중 평균 변화량을 현재 사용률에 더한다.
function forecast(rates, latest) {
  const now = slotAt(latest.time);
  const slotOfDay = now % 48;
  if (slotOfDay < 16) return null; // 08~24시만
  const days = similarDays(rates, Math.floor(now / 48));
  const rate = latest.used / latest.total * 100;
  const predicted = [];
  for (let step = 1; step <= forecastSteps; step++) {
    const changes = days
      .map((day, index) => [rates.get(day * 48 + slotOfDay + step) - rates.get(day * 48 + slotOfDay), index < 5 ? 2 : 1])
      .filter(([change]) => Number.isFinite(change));
    if (changes.length < minSamples) return null;
    predicted.push(Math.min(100, Math.max(0, rate + weightedMean(changes))));
  }
  const seats = value => Math.round(latest.total * (1 - value / 100));
  const at = index => index < 0 ? null : new Date((now + index + 1) * slotMs - KST).toISOString();
  const full = rate >= fullRate;
  const fullIndex = full ? -1 : predicted.findIndex(value => value >= fullRate);
  const relieveIndex = full || fullIndex >= 0
    ? predicted.findIndex((value, index) => index > fullIndex && value < fullRate)
    : -1;
  return {
    seats30: seats(predicted[0]), seats60: seats(predicted[1]), full, fullAt: at(fullIndex), relieveAt: at(relieveIndex),
    points: [rate, ...predicted].map((value, step) => [slotOfDay + step, Math.round(value)])
      .filter(([slot]) => slot >= chartStart && slot <= chartEnd)
  };
}

function summarize(rows, now) {
  const current = now.getTime();
  const grouped = new Map();
  for (const row of rows) {
    const time = new Date(row.observed_at).getTime();
    if (!Number.isFinite(time) || time > current) continue;
    const entries = grouped.get(row.room_name) || [];
    entries.push({ time, total: row.total, used: row.used });
    grouped.set(row.room_name, entries);
  }
  const today = Math.floor(slotAt(current) / 48);
  const chartSlots = Array.from({ length: chartEnd - chartStart + 1 }, (_, index) => chartStart + index);
  const rooms = {};
  for (const [name, entries] of grouped) {
    entries.sort((a, b) => a.time - b.time);
    const latest = entries.at(-1);
    const rates = new Map();
    for (const entry of entries) {
      const slot = slotAt(entry.time);
      if (!rates.has(slot)) rates.set(slot, entry.used / entry.total * 100);
    }
    const days = similarDays(rates, today);
    const curve = rate => chartSlots.flatMap(slot => {
      const value = rate(slot);
      return value == null ? [] : [[slot, Math.round(value)]];
    });
    const fresh = current - latest.time <= maxGapMs;
    const level = fresh ? usualRate(rates, similarDays(rates, Math.floor(slotAt(latest.time) / 48)), slotAt(latest.time) % 48) : null;
    const diff = level == null ? null : latest.used / latest.total * 100 - level;
    rooms[name] = {
      observedAt: new Date(latest.time).toISOString(),
      usual: diff == null ? null : diff > usualMargin ? 'busy' : diff < -usualMargin ? 'quiet' : 'similar',
      forecast: fresh ? forecast(rates, latest) : null,
      today: curve(slot => rates.get(today * 48 + slot)),
      average: curve(slot => usualRate(rates, days, slot))
    };
  }
  return rooms;
}

function createHandler({ query, clock = () => new Date(), env = process.env } = {}) {
  return async (req, res) => {
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    if (req.method !== 'GET') { res.statusCode = 405; res.setHeader('Allow', 'GET'); return res.end(JSON.stringify({ error: 'METHOD_NOT_ALLOWED' })); }
    const location = new URL(req.url, 'http://localhost').searchParams.get('location');
    if (!locations.has(location)) { res.statusCode = 400; return res.end(JSON.stringify({ error: 'INVALID_LOCATION' })); }
    try {
      const now = clock();
      const todayStart = new Date(Math.floor((now.getTime() + KST) / 86400000) * 86400000 - KST - maxGapMs);
      const start = new Date(now.getTime() - lookbackMs);
      const sql = query || require('@neondatabase/serverless').neon(env.SEAT_HISTORY_DATABASE_URL || env.DATABASE_URL);
      const rows = await sql`SELECT r.current_name AS room_name, o.observed_at, o.total, o.used FROM seat_observations o
        JOIN seat_rooms r ON r.id = o.room_id
        WHERE o.location = ${location} AND o.observed_at >= ${start.toISOString()} AND o.observed_at <= ${now.toISOString()}
        AND (o.observed_at >= ${todayStart.toISOString()} OR EXTRACT(MINUTE FROM o.slot_at)::int % 30 = 0) ORDER BY o.observed_at`;
      res.statusCode = 200;
      // 수집은 15분 간격이므로 CDN에서만 잠시 공유한다. 오류는 캐시하지 않는다.
      res.setHeader('Vercel-CDN-Cache-Control', 'public, max-age=60, stale-while-revalidate=300');
      return res.end(JSON.stringify({ rooms: summarize(rows, now) }));
    } catch (error) {
      console.error('Seat history unavailable:', error.name);
      res.statusCode = 503;
      return res.end(JSON.stringify({ error: 'HISTORY_UNAVAILABLE' }));
    }
  };
}
module.exports = { createHandler, summarize };
