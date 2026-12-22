const cheerio = require('cheerio');
const { neon } = require('@neondatabase/serverless');

const targets = {
  studentHall: 'http://203.249.67.222/',
  tBuilding: 'http://203.249.65.81/',
  rBuilding: 'http://223.194.83.66/'
};
const intervalMs = 15 * 60 * 1000;

function parseSeats(html) {
  const $ = cheerio.load(html);
  const required = ['열람실명', '전체좌석', '사용좌석', '잔여좌석'];
  const normalize = value => value.replace(/\s+/g, ' ').trim();
  const tables = $('table').toArray().filter(table => {
    const headers = $(table).find('td.table_title').toArray().map(td => normalize($(td).text()));
    return required.every(header => headers.includes(header));
  }).sort((a, b) => $(a).find('td').length - $(b).find('td').length);
  if (!tables.length) throw new Error('INVALID_TABLE');
  const cells = $(tables[0]).find('td').not('.table_title').toArray().map(td => normalize($(td).text()));
  if (!cells.length || cells.length % 5) throw new Error('INVALID_ROWS');
  const rooms = [];
  const names = new Set();
  for (let i = 0; i < cells.length; i += 5) {
    const name = cells[i];
    if (name === '계') break;
    const numbers = cells.slice(i + 1, i + 4).map(value => {
      if (!/^[\d,]+$/.test(value)) throw new Error('INVALID_COUNT');
      return Number(value.replace(/,/g, ''));
    });
    const [total, used, available] = numbers;
    if (!name || names.has(name) || !numbers.every(Number.isSafeInteger) || total <= 0 || used < 0 || available < 0 || used > total || available > total || used + available !== total) throw new Error('INVALID_ROOM');
    names.add(name);
    rooms.push({ name, total, used, available });
  }
  if (!rooms.length) throw new Error('NO_ROOMS');
  return rooms;
}

async function collectLocation(location, url, slot, sql, fetcher = fetch) {
  let status = 'fetch_error';
  let rooms;
  try {
    const response = await fetcher(url, { signal: AbortSignal.timeout(10000) });
    if (!response.ok) throw new Error('HTTP_ERROR');
    const bytes = await response.arrayBuffer();
    if (bytes.byteLength > 1024 * 1024) throw new Error('RESPONSE_TOO_LARGE');
    status = 'parse_error';
    rooms = parseSeats(new TextDecoder('euc-kr').decode(bytes));
  } catch (error) {
    console.error(`${location}: ${status}`, error.name);
    await sql`INSERT INTO seat_collection_runs (location, slot_at, attempted_at, status)
      VALUES (${location}, ${slot.toISOString()}, ${new Date().toISOString()}, ${status})
      ON CONFLICT (location, slot_at) DO UPDATE SET attempted_at = EXCLUDED.attempted_at, status = CASE WHEN seat_collection_runs.status = 'success' THEN 'success' ELSE EXCLUDED.status END`;
    return;
  }
  const observedAt = new Date();
  // The observations for each room and the successful run commit together.
  await sql.transaction([
    ...rooms.map(room => sql`WITH room AS (
        INSERT INTO seat_rooms (location, current_name) VALUES (${location}, ${room.name})
        ON CONFLICT (location, current_name) DO UPDATE SET current_name = EXCLUDED.current_name RETURNING id
      ) INSERT INTO seat_observations (room_id, location, room_name, slot_at, observed_at, total, used, available)
      SELECT id, ${location}, ${room.name}, ${slot.toISOString()}, ${observedAt.toISOString()}, ${room.total}, ${room.used}, ${room.available} FROM room
      ON CONFLICT (room_id, slot_at) DO NOTHING`),
    sql`INSERT INTO seat_collection_runs (location, slot_at, attempted_at, status)
      VALUES (${location}, ${slot.toISOString()}, ${observedAt.toISOString()}, 'success')
      ON CONFLICT (location, slot_at) DO UPDATE SET attempted_at = EXCLUDED.attempted_at, status = 'success'`
  ]);
  console.log(`${location}: success (${rooms.length} rooms)`);
}

async function main() {
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required');
  const sql = neon(process.env.DATABASE_URL);
  while (true) {
    const slot = new Date(Math.floor(Date.now() / intervalMs) * intervalMs);
    for (const [location, url] of Object.entries(targets)) {
      try { await collectLocation(location, url, slot, sql); }
      catch (error) { console.error(`${location}: database error`, error.name); }
    }
    const delay = Math.max(1000, slot.getTime() + intervalMs - Date.now());
    await new Promise(resolve => setTimeout(resolve, delay));
  }
}

if (require.main === module) main().catch(error => { console.error(error.message); process.exitCode = 1; });
module.exports = { parseSeats, collectLocation };
