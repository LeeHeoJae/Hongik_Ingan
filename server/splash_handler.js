const day = /^(\d{4}-)?(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;
const phrase = value => typeof value === 'string' && value.trim() !== '' && !/[\r\n]/.test(value);
const list = value => Array.isArray(value) ? value : [];

// 대시보드에서 손으로 고치는 값이므로 잘못된 항목만 빼고 나머지는 그대로 내보낸다.
function normalize(config) {
  const events = list(config?.events)
    .map(event => ({ from: event?.from, to: event?.to ?? event?.from, text: event?.text }))
    .filter(({ from, to, text }) => day.test(from) && day.test(to) && from.length === to.length
      && (from.length === 5 || from <= to) && phrase(text));
  return { events, messages: list(config?.messages).filter(phrase) };
}

function createHandler({ fetcher = fetch, env = process.env } = {}) {
  return async (req, res) => {
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    if (req.method !== 'GET') { res.statusCode = 405; res.setHeader('Allow', 'GET'); return res.end(JSON.stringify({ error: 'METHOD_NOT_ALLOWED' })); }
    try {
      const url = new URL(env.GLOBAL_CONFIG || env.EDGE_CONFIG);
      const token = url.searchParams.get('token');
      const response = await fetcher(`${url.origin}${url.pathname}/item/splash`, {
        headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(5000)
      });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const body = JSON.stringify(normalize(await response.json()));
      res.statusCode = 200;
      // 무료 읽기 한도를 아끼도록 CDN에서 5분간 공유한다. 오류는 캐시하지 않는다.
      res.setHeader('Vercel-CDN-Cache-Control', 'public, max-age=300');
      return res.end(body);
    } catch (error) {
      // 연결 문자열에 토큰이 있어 메시지는 남기지 않는다.
      console.error('Splash config unavailable:', error.name);
      res.statusCode = 503;
      return res.end(JSON.stringify({ error: 'SPLASH_UNAVAILABLE' }));
    }
  };
}
module.exports = { createHandler, normalize };
