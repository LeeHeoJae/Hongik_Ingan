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
test('forecast and chart follow recent same-type days', () => {
  // 2026-11-11은 수요일. 직전 평일 3일은 13:00 50% → 13:30 70% → 14:00 이후 85% → 17:00 이후 40%.
  const at = (day, minutes) => new Date(Date.UTC(2026, 10, day, 4) + minutes * 60000);
  const row = (day, minutes, used, name = '노트북') => ({ room_name: name, observed_at: at(day, minutes), total: 100, used });
  const usedAt = step => step === 0 ? 50 : step === 1 ? 70 : step < 8 ? 85 : 40;
  const past = [6, 9, 10].flatMap(day => Array.from({ length: 13 }, (_, step) => row(day, step * 30, usedAt(step))));
  const room = summarize([...past, row(11, 0, 55)], at(11, 1))['노트북'];
  const { points, ...forecast } = room.forecast;
  assert.deepEqual(forecast, { seats30: 25, seats60: 10, full: false, fullAt: at(11, 60).toISOString(), relieveAt: at(11, 240).toISOString() });
  assert.deepEqual(points.slice(0, 3), [[26, 55], [27, 75], [28, 90]]); // 26번 슬롯 = 13:00
  assert.equal(room.usual, 'similar');
  assert.deepEqual(room.today, [[26, 55]]);
  assert.deepEqual(room.average.slice(0, 2), [[26, 50], [27, 70]]);
  const short = summarize([...past.slice(13), row(11, 0, 55)], at(11, 1))['노트북'];
  assert.equal(short.forecast, null);
  assert.equal(short.usual, null);
  assert.deepEqual(short.average, []);
  const stale = summarize([...past, row(11, 0, 55)], at(11, 21))['노트북'];
  assert.equal(stale.forecast, null);
  assert.equal(stale.usual, null);
  const other = summarize([...past, row(11, 0, 65)].map(r => ({ ...r, room_name: '일반' })), at(11, 1))['일반'];
  assert.equal(other.forecast.seats30, 15);
  assert.equal(other.usual, 'busy');
});
test('forecast weights the latest 5 similar days twice as much as the prior 5', () => {
  // 2026-11-16(월) 기준 직전 평일 10일: 11/2~11/6(이전 5일, +0), 11/9~11/13(최근 5일, +30)
  // 가중 평균 변화량 = (5*2*30 + 5*1*0) / (5*2 + 5*1) = 300 / 15 = 20
  const at = (day, minutes) => new Date(Date.UTC(2026, 10, day, 4) + minutes * 60000);
  const row = (day, minutes, used) => ({ room_name: '노트북', observed_at: at(day, minutes), total: 100, used });
  const prior = [2, 3, 4, 5, 6].flatMap(day => Array.from({ length: 13 }, (_, step) => row(day, step * 30, 50)));
  const recent = [9, 10, 11, 12, 13].flatMap(day => Array.from({ length: 13 }, (_, step) => row(day, step * 30, step === 0 ? 50 : 80)));
  const room = summarize([...prior, ...recent, row(16, 0, 40)], at(16, 1))['노트북'];
  assert.equal(room.forecast.seats30, 40); // 40% + 20%p = 60% 사용 → 40석 잔여
  assert.equal(room.forecast.seats60, 40);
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
  assert.equal(res.headers['Cache-Control'], 'no-store');
  assert.equal(res.headers['Vercel-CDN-Cache-Control'], undefined);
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
    const res = { headers: {}, setHeader(k, v) { this.headers[k] = v; }, end(body) { this.body = JSON.parse(body); } };
    await handler({ method: 'GET', url: '/api/seat-history?location=tBuilding' }, res);
    assert.equal(res.statusCode, 200);
    assert.equal(res.body.rooms['노트북'].observedAt.length, 24);
    assert.equal(res.headers['Cache-Control'], 'no-store');
    assert.equal(res.headers['Vercel-CDN-Cache-Control'], 'public, max-age=60, stale-while-revalidate=300');
  } finally { await db.close(); }
});
