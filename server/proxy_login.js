const { ProxyCookieJar } = require('./proxy_cookies');
const { preconnectAfterLogin } = require('./proxy_upstream');

const LOGIN_BUDGET_MS = 27000;
const STEP_BUDGET_MS = 9000;

const LOGIN_PAGE = { method: 'GET', url: 'https://my.hongik.ac.kr/my/login.do' };
const CREDENTIAL_CHECK = { method: 'POST', url: 'https://ap.hongik.ac.kr/login/LoginCheck_SSO.php' };
const SSO_LOGIN = {
  method: 'POST',
  url: 'https://ap.hongik.ac.kr/login/LoginExec3.php',
  origin: 'https://ap.hongik.ac.kr',
  referer: 'https://ap.hongik.ac.kr/login/login.jsp'
};
const ATTENDANCE_LOGIN = {
  method: 'GET',
  url: 'https://at.hongik.ac.kr/login.jsp',
  referer: 'https://my.hongik.ac.kr/'
};
const ATTENDANCE_PAGE = {
  method: 'GET',
  url: 'https://at.hongik.ac.kr/index.jsp',
  referer: 'https://at.hongik.ac.kr/login.jsp'
};

// Runs the login requests in order and returns every response as it came.
// The app interprets them; this only decides whether the next step may run.
// Credentials and cookies live in memory for this one call and are not logged.
async function runLogin({ requestUpstream, headers, body, includeLoginPage }) {
  const deadlineMs = Date.now() + LOGIN_BUDGET_MS;
  const targetCookieJar = new ProxyCookieJar(new URL(LOGIN_PAGE.url), headers);
  const steps = [];

  const run = async (step) => {
    const startedAt = Date.now();
    const url = new URL(step.url);
    preconnectAfterLogin(url);
    const result = { method: step.method, url: step.url };
    try {
      const upstream = await requestUpstream(
        url,
        { method: step.method, headers: stepHeaders(headers, step), targetCookieJar },
        step.method === 'POST' ? body : Buffer.alloc(0),
        0,
        Math.min(deadlineMs, startedAt + STEP_BUDGET_MS)
      );
      result.status = upstream.statusCode || 502;
      result.body = upstream.body.toString('utf8');
      result.setCookies = upstream.targetSetCookies;
    } catch (error) {
      // Same status the proxy gives a failed request.
      console.error('[proxy] login !!', step.method, step.url, error.code || error.message);
      result.status = 502;
      result.body = '';
      result.setCookies = [];
    }
    console.info('[proxy] login <-', result.status, step.method, step.url,
      `${result.body.length}chars`, `${Date.now() - startedAt}ms`);
    steps.push(result);
    return result.status >= 200 && result.status < 300 ? result.body : null;
  };

  if (includeLoginPage && await run(LOGIN_PAGE) === null) return steps;
  if (!canLogIn(await run(CREDENTIAL_CHECK))) return steps;
  const ssoPage = await run(SSO_LOGIN);
  if (ssoPage === null || !saveScriptCookies(targetCookieJar, ssoPage)) return steps;
  if (await run(ATTENDANCE_LOGIN) === null) return steps;
  await run(ATTENDANCE_PAGE);
  return steps;
}

function stepHeaders(requestHeaders, step) {
  const headers = { ...requestHeaders, 'accept-encoding': 'identity' };
  for (const name of Object.keys(headers)) {
    if (name.startsWith('x-target-') || (step.method === 'GET' && name === 'content-type')) {
      delete headers[name];
    }
  }
  if (step.origin) headers['x-target-origin'] = step.origin;
  if (step.referer) headers['x-target-referer'] = step.referer;
  return headers;
}

// Stops on rejection and when the account needs a security code.
function canLogIn(body) {
  try {
    const result = JSON.parse(body);
    return result?.result_code === 'Y' && String(result.pin_use) !== '1';
  } catch {
    return false;
  }
}

// The SSO page sets its shared cookies from JavaScript, not Set-Cookie.
function saveScriptCookies(jar, body) {
  try {
    for (const [, name, value] of body.matchAll(/SetCookie\s*\(\s*'([^']+)'\s*,\s*'([^']+)'/g)) {
      jar.save({
        name, value, domain: 'hongik.ac.kr', hostOnly: false, path: '/', secure: true, expiresAt: null
      });
    }
    return true;
  } catch {
    return false;
  }
}

module.exports = { runLogin };
