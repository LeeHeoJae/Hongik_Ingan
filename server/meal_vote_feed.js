const { load } = require('cheerio');
const { normalizeItems } = require('./meal_vote_identity');

// 앱의 cafeteria_menu_parser.dart와 같은 규칙을 쓴다.
const holiday = /^(신정|설날?|추석|삼일절|31절|노동절|근로자의날|어린이날|부처님오신날|현충일|제헌절|광복절|개천절|한글날|성탄절|크리스마스|(대체|임시)?공휴일|휴무|(지방|대통령|국회의원)선거)(연휴|일)?$/;
const noMenu = /^$|^등록된식단이없습니다$|운영X|^새해복많이받으세요$|보내시길(기원합니다|바랍니다)$/;

function isMenuItem(item) {
  // `*대체 공휴일*`처럼 꾸민 문구도 알아보도록 글자만 남긴다.
  const letters = item.replace(/[^가-힣0-9A-Za-z]/g, '');
  return !noMenu.test(letters) && !holiday.test(letters);
}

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
  const items = normalizeItems($.root().text().split(/\r?\n/)).filter(isMenuItem);
  return items.length ? items : null;
}

module.exports = { validateLunchFeed, parseStudentLunchRow };
