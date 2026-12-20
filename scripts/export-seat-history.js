// 좌석 수집 기록을 CSV로 내보낸다. DB는 읽기만 한다.
// node --env-file=.env.local scripts/export-seat-history.js build/seats.csv
const fs = require('node:fs');
const { neon } = require('@neondatabase/serverless');

async function exportSeats() {
  const output = process.argv[2];
  if (!output) throw new Error('Output path is required');
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required');
  const sql = neon(process.env.DATABASE_URL);
  const rows = await sql`SELECT location, room_name, slot_at, total, used
    FROM seat_observations ORDER BY location, room_name, slot_at`;
  const lines = rows.map(row => [row.location, row.room_name, new Date(row.slot_at).toISOString(), row.total, row.used].join(','));
  fs.writeFileSync(output, ['location,room,slot,total,used', ...lines].join('\n') + '\n');
  console.log(`${rows.length} rows exported.`);
}
exportSeats().catch(error => { console.error('Seat export failed:', error.name, error.code || ''); process.exitCode = 1; });
