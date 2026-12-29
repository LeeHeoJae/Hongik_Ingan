const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHandler, normalize } = require('../server/splash_handler');

const env = { GLOBAL_CONFIG: 'https://global-config.vercel.com/ecfg_test?token=secret' };
async function call(options, method = 'GET') {
  const res = { headers: {}, setHeader(k, v) { this.headers[k] = v; }, end(body) { this.body = JSON.parse(body); } };
  await createHandler({ env, ...options })({ method, url: '/api/splash' }, res);
  return res;
}

test('normalize keeps valid entries and drops hand-editing mistakes', () => {
  const valid = [
    { from: '12-24', to: '12-25', text: '성탄' },
    { from: '12-30', to: '01-02', text: '연말연시' },
    { from: '2027-05-12', to: '2027-05-14', text: '대동제' }
  ];
  assert.deepEqual(normalize({
    events: [
      ...valid,
      { from: '2027-03-02', text: '하루' },
      { from: '2027-05-14', to: '2027-05-12', text: '거꾸로' },
      { from: '2027-05-12', to: '05-14', text: '형식 섞임' },
      { from: '13-01', to: '13-01', text: '없는 달' },
      { from: '01-01', to: '01-01', text: ' ' },
      null
    ],
    messages: ['문구', '', '두\n줄', 3]
  }), { events: [...valid, { from: '2027-03-02', to: '2027-03-02', text: '하루' }], messages: ['문구'] });
  for (const broken of [null, 'x', {}, { events: {}, messages: 'x' }]) {
    assert.deepEqual(normalize(broken), { events: [], messages: [] });
  }
});

test('reads the splash item and shares only successful responses', async () => {
  let request;
  const ok = await call({ fetcher: async (url, options) => {
    request = { url, authorization: options.headers.Authorization };
    return Response.json({ events: [], messages: ['문구'] });
  } });
  assert.deepEqual(request, { url: 'https://global-config.vercel.com/ecfg_test/item/splash', authorization: 'Bearer secret' });
  assert.equal(ok.statusCode, 200);
  assert.deepEqual(ok.body, { events: [], messages: ['문구'] });
  assert.equal(ok.headers['Vercel-CDN-Cache-Control'], 'public, max-age=300');
  for (const options of [{ env: {} }, { fetcher: async () => new Response('', { status: 401 }) }]) {
    const failed = await call(options);
    assert.equal(failed.statusCode, 503);
    assert.equal(failed.headers['Vercel-CDN-Cache-Control'], undefined);
  }
  assert.equal((await call({}, 'POST')).statusCode, 405);
});
