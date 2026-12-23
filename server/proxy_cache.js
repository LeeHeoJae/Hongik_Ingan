// Menu responses are served fresh for a short time, so a bad or corrected page
// does not last all day. The saved copy stays an outage fallback until KST midnight.
const MENU_FRESH_MS = 30 * 60 * 1000;
const KST_OFFSET_MS = 9 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;
const SEAT_CACHE_TTL_MS = 2 * 1000;
const SEAT_HOSTS = new Set([
  '203.249.67.222',
  '203.249.65.81',
  '223.194.83.66'
]);

class PublicResponseCache {
  constructor(maxEntries = 32) {
    this.maxEntries = maxEntries;
    this.entries = new Map();
  }

  get(key, nowMs = Date.now()) {
    const entry = this.entries.get(key);
    if (!entry) {
      return null;
    }
    if (entry.expiresAtMs <= nowMs) {
      this.entries.delete(key);
      return null;
    }
    return entry.value;
  }

  set(key, value, ttlMs, nowMs = Date.now()) {
    this.deleteExpired(nowMs);
    if (!this.entries.has(key) && this.entries.size >= this.maxEntries) {
      const oldestKey = this.entries.keys().next().value;
      this.entries.delete(oldestKey);
    }
    this.entries.delete(key);
    this.entries.set(key, { value, expiresAtMs: nowMs + ttlMs });
  }

  deleteExpired(nowMs = Date.now()) {
    for (const [key, entry] of this.entries) {
      if (entry.expiresAtMs <= nowMs) {
        this.entries.delete(key);
      }
    }
  }

  clear() {
    this.entries.clear();
  }
}

function currentKstCacheDay(now = new Date()) {
  return new Date(now.getTime() + KST_OFFSET_MS)
    .toISOString()
    .slice(0, 10);
}

function classifyPublicCachePolicy(req, targetUrl, proxyRequestUrl, now = new Date()) {
  if (!isPublicCacheRequest(req)) {
    return null;
  }

  if (isMenuTarget(targetUrl)) {
    const cacheDay = proxyRequestUrl.searchParams.get('cache-day');
    const cacheBust = proxyRequestUrl.searchParams.get('cache-bust');
    if (
      !hasExactQueryParameters(
        proxyRequestUrl,
        cacheBust == null ? ['url', 'cache-day'] : ['url', 'cache-day', 'cache-bust'],
      ) ||
      cacheDay !== currentKstCacheDay(now)
    ) {
      return null;
    }
    const expiresAtMs = Math.floor((now.getTime() + KST_OFFSET_MS) / DAY_MS + 1)
      * DAY_MS - KST_OFFSET_MS;
    const memoryTtlMs = expiresAtMs - now.getTime();
    return {
      type: 'menu',
      cacheDay,
      expiresAtMs,
      memoryTtlMs,
      cacheControl: 'public, max-age=0, must-revalidate',
      // Manual refresh bypasses the CDN; ordinary requests cache while fresh.
      vercelCacheControl: cacheBust == null
        ? `public, max-age=${Math.floor(Math.min(memoryTtlMs, MENU_FRESH_MS) / 1000)}`
        : 'no-store'
    };
  }

  if (
    isSeatTarget(targetUrl) &&
    hasExactQueryParameters(proxyRequestUrl, ['url'])
  ) {
    return {
      type: 'seat',
      cacheDay: null,
      memoryTtlMs: SEAT_CACHE_TTL_MS,
      cacheControl: 'public, max-age=0, must-revalidate',
      vercelCacheControl: 'public, max-age=2, stale-while-revalidate=3'
    };
  }

  return null;
}

function isPublicCacheRequest(req) {
  if (req.method !== 'GET') {
    return false;
  }
  return !headerValue(req.headers, 'authorization') &&
    !headerValue(req.headers, 'x-target-cookie') &&
    headerValue(req.headers, 'x-target-cookie-store') === undefined;
}

function isMenuTarget(targetUrl) {
  if (
    targetUrl.protocol !== 'https:' ||
    targetUrl.hostname !== 'apps.hongik.ac.kr' ||
    targetUrl.pathname !== '/food/food_m.php'
  ) {
    return false;
  }
  if (!hasExactQueryParameters(targetUrl, ['p'])) {
    return false;
  }
  const page = Number(targetUrl.searchParams.get('p'));
  return Number.isInteger(page) && page >= 1 && page <= 5;
}

function isSeatTarget(targetUrl) {
  return targetUrl.protocol === 'http:' &&
    SEAT_HOSTS.has(targetUrl.hostname) &&
    targetUrl.pathname === '/' &&
    [...targetUrl.searchParams.keys()].length === 0;
}

function hasExactQueryParameters(url, expectedNames) {
  const actualNames = [...url.searchParams.keys()].sort();
  const sortedExpectedNames = [...expectedNames].sort();
  return actualNames.length === sortedExpectedNames.length &&
    actualNames.every((name, index) => name === sortedExpectedNames[index]);
}

function headerValue(headers, targetName) {
  for (const [name, value] of Object.entries(headers || {})) {
    if (name.toLowerCase() === targetName) {
      return Array.isArray(value) ? value[0] : value;
    }
  }
  return undefined;
}

function shouldBypassPublicCache(headers) {
  const pragma = String(headerValue(headers, 'pragma') || '').toLowerCase();
  const cacheControl = String(
    headerValue(headers, 'cache-control') || ''
  ).toLowerCase();
  return pragma.split(',').some((part) => part.trim() === 'no-cache') ||
    cacheControl.split(',').some((part) => {
      const directive = part.trim();
      return directive === 'no-cache' || directive === 'no-store';
    });
}

function isCacheablePublicResponse(policy, upstream) {
  return policy !== null &&
    upstream.statusCode === 200 &&
    Buffer.isBuffer(upstream.body) &&
    upstream.body.length > 0 &&
    Array.isArray(upstream.targetSetCookies) &&
    upstream.targetSetCookies.length === 0 &&
    !upstream.headers['set-cookie'] &&
    !upstream.headers.location;
}

function menuFreshMsLeft(policy, upstream, nowMs = Date.now()) {
  const freshUntilMs = Date.parse(upstream.fetchedAt) + MENU_FRESH_MS;
  return Math.max(0, Math.min(policy.expiresAtMs, freshUntilMs) - nowMs);
}

function publicCacheKey(policy, targetUrl, requestHeaders, acceptEncoding) {
  return [
    policy.type,
    policy.cacheDay || '-',
    targetUrl.toString(),
    String(headerValue(requestHeaders, 'accept') || ''),
    acceptEncoding
  ].join('|');
}

module.exports = {
  PublicResponseCache,
  classifyPublicCachePolicy,
  currentKstCacheDay,
  isSeatTarget,
  isCacheablePublicResponse,
  menuFreshMsLeft,
  publicCacheKey,
  shouldBypassPublicCache
};
