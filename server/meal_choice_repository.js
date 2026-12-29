const { neon } = require('@neondatabase/serverless');

function createRepository(env = process.env, { sql: client } = {}) {
  if (!env.DATABASE_URL) {
    throw new Error('VOTING_NOT_CONFIGURED');
  }
  const sql = client || neon(env.DATABASE_URL);
  return {
    // One query: each round trip to the database region takes about 70 ms.
    async day(date) {
      const rows = await sql`SELECT d.synced_at AS "syncedAt", p.id, p.options,
          p.a_votes AS "aVotes", p.b_votes AS "bVotes", p.version
        FROM meal_choice_days d
        LEFT JOIN meal_choice_polls p ON p.menu_date = d.menu_date AND p.active
        WHERE d.menu_date = ${date}::date`;
      if (!rows[0]) return { syncedAt: null, poll: null };
      const { syncedAt, ...poll } = rows[0];
      return { syncedAt, poll: poll.id ? poll : null };
    },
    async sync(date, poll) {
      await sql`SELECT sync_lunch_poll(${date}::date, ${JSON.stringify(poll)}::jsonb)`;
    },
    async personalPoll(date, id, key) {
      const rows = await sql`SELECT p.id, c.choice, p.a_votes AS "aVotes", p.b_votes AS "bVotes", p.version
        FROM meal_choice_polls p
        LEFT JOIN meal_choices c ON c.poll_id = p.id AND c.voter_key = ${key}
        WHERE p.menu_date = ${date}::date AND p.id = ${id} AND p.active`;
      return rows[0] || null;
    },
    async vote(id, key, choice) {
      const rows = await sql`SELECT set_lunch_choice(${id}, ${key}, ${choice}::text) AS result`;
      return rows[0].result;
    },
    async purge() { await sql`SELECT purge_meal_choices()`; }
  };
}
module.exports = { createRepository };
