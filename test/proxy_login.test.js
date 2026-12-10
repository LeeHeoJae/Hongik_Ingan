const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const https = require('node:https');
const test = require('node:test');
const { PreconnectAgent } = require('../server/preconnect_agent');
const handler = require('../api/proxy');

const credentials = 'USER_ID=student&PASSWD=p%26w';
const emptyStore = Buffer.from('[]').toString('base64url');
const accepted = JSON.stringify({ result_code: 'Y', pin_use: '0' });

// Responses by path; a function receives the attempt's request options.
function mockSchool(t, overrides = {}) {
  const responses = {
    '/my/login.do': { body: 'page', cookies: ['MY=1; Path=/; Secure'] },
    '/login/LoginCheck_SSO.php': { body: accepted },
    '/login/LoginExec3.php': { body: "<script>SetCookie('SSO', 'shared');</script>" },
    '/login.jsp': { body: 'activated', cookies: ['JSESSIONID=at; Path=/; Secure'] },
    '/index.jsp': { body: '수업' },
    ...overrides
  };
  const requests = [];
  t.mock.method(PreconnectAgent.prototype, 'preconnect', () => {});
  t.mock.method(https, 'request', (url, options, callback) => {
    const request = new EventEmitter();
    const sent = { path: url.pathname, method: options.method, headers: options.headers, body: '' };
    request.setTimeout = () => request;
    request.destroy = () => {};
    request.write = (chunk) => { sent.body += chunk; };
    request.end = () => {
      requests.push(sent);
      queueMicrotask(() => {
        const { status = 200, body, cookies, error } = responses[url.pathname];
        if (error) return request.emit('error', Object.assign(new Error('failed'), { code: error }));
        const response = new EventEmitter();
        response.statusCode = status;
        response.headers = cookies ? { 'set-cookie': cookies } : {};
        callback(response);
        response.emit('data', Buffer.from(body));
        response.emit('end');
      });
    };
    return request;
  });
  return requests;
}

async function login({ mode = 'full', method = 'POST', headers = {} } = {}) {
  const req = new EventEmitter();
  req.method = method;
  req.url = `/api/proxy?login=${mode}`;
  req.headers = {
    host: 'local.invalid',
    'content-type': 'application/x-www-form-urlencoded',
    'accept-encoding': 'gzip',
    'x-target-cookie-store': emptyStore,
    ...headers
  };
  const res = {
    headers: {},
    setHeader(name, value) { this.headers[name.toLowerCase()] = value; },
    end(body) { this.body = body; }
  };
  const operation = handler(req, res);
  queueMicrotask(() => {
    req.emit('data', Buffer.from(credentials));
    req.emit('end');
  });
  await operation;
  return { res, steps: res.statusCode === 200 ? JSON.parse(res.body).steps : null };
}

const paths = (items) => items.map((item) => item.path || new URL(item.url).pathname);

test('login runs the five steps in order with scoped cookies', async (t) => {
  const requests = mockSchool(t);
  const { res, steps } = await login();
  assert.deepEqual(paths(requests), [
    '/my/login.do', '/login/LoginCheck_SSO.php', '/login/LoginExec3.php', '/login.jsp', '/index.jsp'
  ]);
  assert.deepEqual(paths(steps), paths(requests));
  assert.deepEqual(requests.map((r) => r.body), ['', credentials, credentials, '', '']);
  assert.deepEqual(requests.map((r) => r.headers.cookie),
    [undefined, undefined, undefined, 'SSO=shared', 'SSO=shared; JSESSIONID=at']);
  assert.deepEqual(requests.map((r) => r.headers['content-type'] !== undefined),
    [false, true, true, false, false]);
  assert.equal(requests[2].headers.origin, 'https://ap.hongik.ac.kr');
  assert.equal(requests[2].headers.referer, 'https://ap.hongik.ac.kr/login/login.jsp');
  assert.equal(requests[3].headers.referer, 'https://my.hongik.ac.kr/');
  assert.ok(requests.every((r) => r.headers['accept-encoding'] === 'identity'));
  assert.ok(requests.every((r) => !Object.keys(r.headers).some((name) => name.startsWith('x-target-'))));
  assert.equal(steps[4].body, '수업');
  assert.deepEqual(JSON.parse(Buffer.from(steps[3].setCookies, 'base64url')), [
    { url: 'https://at.hongik.ac.kr/login.jsp', cookies: ['JSESSIONID=at; Path=/; Secure'] }
  ]);
  assert.equal(steps[4].setCookies, null);
  assert.equal(res.headers['cache-control'], 'no-store');
});

test('a prepared login page is not requested again', async (t) => {
  const requests = mockSchool(t);
  await login({ mode: 'prepared' });
  assert.equal(requests.length, 4);
  assert.equal(requests[0].path, '/login/LoginCheck_SSO.php');
});

for (const [name, body] of [
  ['rejected credentials', JSON.stringify({ result_code: 'N' })],
  ['a required security code', JSON.stringify({ result_code: 'Y', pin_use: 1 })],
  ['an unreadable check', '<html>']
]) {
  test(`login stops after ${name}`, async (t) => {
    const requests = mockSchool(t, { '/login/LoginCheck_SSO.php': { body } });
    const { steps } = await login();
    assert.equal(requests.length, 2);
    assert.equal(steps.at(-1).body, body);
  });
}

test('a failed credential request is reported once and never resent', async (t) => {
  for (const failure of [{ error: 'ECONNRESET' }, { status: 503, body: 'busy' }]) {
    const requests = mockSchool(t, { '/login/LoginExec3.php': failure });
    const { steps } = await login();
    assert.equal(requests.filter((r) => r.path === '/login/LoginExec3.php').length, 1);
    assert.equal(steps.length, 3);
    assert.equal(steps[2].status, failure.status || 502);
    t.mock.restoreAll();
  }
});

test('logs contain neither credentials nor cookie values', async (t) => {
  mockSchool(t);
  const lines = [];
  for (const level of ['info', 'warn', 'error']) {
    t.mock.method(console, level, (...args) => lines.push(args.join(' ')));
  }
  await login();
  assert.ok(lines.length > 0);
  assert.doesNotMatch(lines.join('\n'), /student|p%26w|shared|JSESSIONID/);
});

test('login refuses other methods, modes, sites, and cookie metadata', async (t) => {
  const requests = mockSchool(t);
  assert.equal((await login({ method: 'GET' })).res.statusCode, 400);
  assert.equal((await login({ mode: 'other' })).res.statusCode, 400);
  assert.equal((await login({ headers: { 'sec-fetch-site': 'cross-site' } })).res.statusCode, 403);
  assert.equal((await login({ headers: { 'x-target-cookie-store': 'bad' } })).res.statusCode, 400);
  assert.equal(requests.length, 0);
});
