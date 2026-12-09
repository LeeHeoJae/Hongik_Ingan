const { load } = require('cheerio');
const { normalizeItems, menuId } = require('./meal_vote_identity');

const noMenu = new Set([
  '등록된 식단이 없습니다.', '운영X', '신정', '설날', '삼일절', '3.1절',
  '어린이날', '부처님오신날', '현충일', '제헌절', '광복절', '추석',
  '개천절', '한글날', '성탄절', '크리스마스', '대체공휴일', '임시공휴일', '휴무', '공휴일'
]);

function safeDecodeURIComponent(value) {
  try {
    return decodeURIComponent(value);
  } catch {
    try {
      return decodeURIComponent(value.replace(/%(?![0-9A-Fa-f]{2})/g, '%25'));
    } catch {
      return value;
    }
  }
}

function validateLunchFeed(feed) {
  if (feed === null || (typeof feed === 'object' && !Array.isArray(feed) && Object.keys(feed).length === 0)) {
    return [];
  }
  if (feed?.result !== 'Y' || !Array.isArray(feed.RESTDATA)) throw new Error('INVALID_FEED');
  return feed.RESTDATA;
}

function parseStudentLunchRow(row, date) {
  if (row.REST_NO !== '3' || !['1', '2'].includes(row.PRICELEVEL) || row.MENU_DATE !== date.replaceAll('-', '')) {
    return null;
  }
  if (typeof row.MENU !== 'string') throw new Error('INVALID_FEED');
  const html = safeDecodeURIComponent(row.MENU).replace(/<br\s*\/?>/gi, '\n');
  const $ = load(html, {}, false);
  const items = normalizeItems($.root().text().split(/\r?\n/)).filter((item) => !noMenu.has(item));
  return items.length ? items : null;
}

function parseStudentLunch(feed, date) {
  const rows = validateLunchFeed(feed);
  const result = [];
  for (const row of rows) {
    const items = parseStudentLunchRow(row, date);
    if (items) result.push({ id: menuId(date, items), items });
  }
  return [...new Map(result.map((meal) => [meal.id, meal])).values()];
}

module.exports = { parseStudentLunch, validateLunchFeed, parseStudentLunchRow };
