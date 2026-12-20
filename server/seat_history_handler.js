const locations = new Set(['studentHall', 'tBuilding', 'rBuilding']);
const KST = 9 * 3600000;
// 15분 수집 주기와 30분 비교 구간에 각각 수집 지연 여유 5분을 더한 값
const maxGapMs = 20 * 60000;
const recentMs = 35 * 60000;

function summarize(rows, now) {
  const current = now.getTime();
  const kstDay = Math.floor((current + KST) / 86400000) * 86400000 - KST;
  const grouped = new Map();
  for (const row of rows) {
    const time = new Date(row.observed_at).getTime();
    if (!Number.isFinite(time) || time > current) continue;
    const entries = grouped.get(row.room_name) || [];
    entries.push({ time, available: row.available, total: row.total, used: row.used });
    grouped.set(row.room_name, entries);
  }
  const rooms = {};
  for (const [name, entries] of grouped) {
    entries.sort((a, b) => a.time - b.time);
    const latest = entries.at(-1);
    const previous = entries.filter(e => Math.abs(e.time - (latest.time - 1800000)) <= 300000)
      .sort((a, b) => Math.abs(a.time - (latest.time - 1800000)) - Math.abs(b.time - (latest.time - 1800000)))[0];
    const fresh = current - latest.time <= maxGapMs;
    const hours = [];
    const currentHour = new Date(current + KST).getUTCHours();
    for (let hour = 0; hour <= currentHour; hour++) {
      const samples = entries.filter(e => e.time >= kstDay + hour * 3600000 && e.time < kstDay + (hour + 1) * 3600000);
      const partial = hour === currentHour;
      hours.push({ hour, count: samples.length, partial,
        rate: samples.length && (partial || samples.length >= 3)
          ? Math.round(samples.reduce((sum, e) => sum + e.used / e.total * 100, 0) / samples.length) : null });
    }
    rooms[name] = {
      observedAt: new Date(latest.time).toISOString(),
      delta: fresh && previous && previous.total === latest.total ? latest.available - previous.available : null,
      recent: entries.filter(e => e.time >= latest.time - recentMs).map(e => ({ at: new Date(e.time).toISOString(), available: e.available, total: e.total })),
      hours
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
      const start = new Date(Math.floor((now.getTime() + KST) / 86400000) * 86400000 - KST - recentMs);
      const sql = query || require('@neondatabase/serverless').neon(env.DATABASE_URL);
      const rows = await sql`SELECT r.current_name AS room_name, o.observed_at, o.total, o.used, o.available FROM seat_observations o
        JOIN seat_rooms r ON r.id = o.room_id
        WHERE o.location = ${location} AND o.observed_at >= ${start.toISOString()} AND o.observed_at <= ${now.toISOString()} ORDER BY o.observed_at`;
      res.statusCode = 200;
      return res.end(JSON.stringify({ rooms: summarize(rows, now) }));
    } catch (error) {
      console.error('Seat history unavailable:', error.name);
      res.statusCode = 503;
      return res.end(JSON.stringify({ error: 'HISTORY_UNAVAILABLE' }));
    }
  };
}
module.exports = { createHandler, summarize };
