// TEMPORARY: checks whether Heyoung answers an anonymous boot call from Vercel.
// Sends no credentials and returns no cookies or keys. Do not merge.
module.exports = async function handler(req, res) {
  const startedAt = Date.now();
  const result = { region: process.env.VERCEL_REGION || null };
  try {
    const response = await fetch('https://campus.heyoung.co.kr:18091/service/HCO0201S01', {
      method: 'POST',
      headers: { 'content-type': 'application/json;charset=UTF-8', accept: 'application/json' },
      signal: AbortSignal.timeout(10000),
      body: JSON.stringify({
        REQ_COM: {
          serviceId: 'HCO0201S01', screenId: 'AppRoot', langCd: 'KO',
          clientAgent: 'mozilla/5.0', clientOS: 'android', univCd: 'HIUV'
        },
        REQ_DAT: {
          univ: 'HIUV', plat: 'android', code: '95', version: '1.7.0',
          versionSource: 'TARGET', locale: 'ko', localeVersion: '', heyTalkPolicyVersion: ''
        }
      })
    });
    result.status = response.status;
    const data = await response.json();
    result.tranState = data.RES_COM?.tranState ?? null;
    result.errorCode = data.RES_ERR?.errorCode ?? null;
    result.hasKey = Boolean(data.RES_DAT?.enckey);
  } catch (error) {
    result.error = error.cause?.code || error.name;
  }
  result.ms = Date.now() - startedAt;
  res.statusCode = 200;
  res.setHeader('Content-Type', 'application/json');
  res.setHeader('Cache-Control', 'no-store');
  res.end(JSON.stringify(result));
};
