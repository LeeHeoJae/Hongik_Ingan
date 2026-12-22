const fs = require('node:fs');
const { neon } = require('@neondatabase/serverless');

async function migrate() {
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required');
  const sql = neon(process.env.DATABASE_URL);
  const source = fs.readFileSync('migrations/003_seat_history.sql', 'utf8');
  await sql.transaction(source.split('-- statement-breakpoint').map(statement => sql.query(statement.trim())));
  console.log('Seat history schema applied.');
}
migrate().catch(() => { console.error('Seat migration failed. Check DATABASE_URL and database access.'); process.exitCode = 1; });
