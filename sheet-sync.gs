/**
 * ΛΘ Chapter: Supabase -> Google Sheet sync (Google Apps Script)
 *
 * What it does: every few minutes it reads the ledger from Supabase and rebuilds
 *   - one tab per school year ("FY 2026-27", September to August) with debits, credits
 *     and a running balance that carries over from the year before
 *   - a "Summary" tab with totals per year and per category
 * The Sheet is a READ-ONLY mirror. Never type in the FY tabs: they are rewritten each sync.
 * The real records live in Supabase. Add your own notes in a separate tab.
 *
 * Secrets live in Project Settings > Script properties (never in the sheet cells):
 *   SUPABASE_URL          e.g. https://abcdxyz.supabase.co
 *   SUPABASE_SERVICE_KEY  the service_role / secret key (keeps this script able to read the ledger)
 */

var FY_START_MONTH = 9;   // September
var HEADERS = ['Date', 'Description', 'Category', 'Event', 'Debit (out)', 'Credit (in)',
               'Balance', 'E-transfer ref', 'Receipt #', 'Notes'];

/* ------------------------------ menu + triggers ------------------------------ */

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Chapter')
    .addItem('Sync now', 'syncLedger')
    .addItem('Turn on automatic sync (every 15 min)', 'installTrigger')
    .addItem('Turn off automatic sync', 'removeTriggers')
    .addToUi();
}

function installTrigger() {
  removeTriggers();
  ScriptApp.newTrigger('syncLedger').timeBased().everyMinutes(15).create();
  SpreadsheetApp.getActive().toast('Automatic sync is on (every 15 minutes).');
}

function removeTriggers() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'syncLedger') ScriptApp.deleteTrigger(t);
  });
}

/* ------------------------------ main sync ------------------------------ */

function syncLedger() {
  var rows = fetchLedger_();
  var data = buildYears_(rows);
  var ss = SpreadsheetApp.getActive();

  data.order.forEach(function (fy) { writeYearSheet_(ss, data.years[fy]); });
  writeSummary_(ss, data);
  ss.toast('Synced ' + rows.length + ' ledger entries.');
}

function fetchLedger_() {
  var p = PropertiesService.getScriptProperties();
  var url = p.getProperty('SUPABASE_URL');
  var key = p.getProperty('SUPABASE_SERVICE_KEY');
  if (!url || !key) throw new Error('Add SUPABASE_URL and SUPABASE_SERVICE_KEY in Project Settings > Script properties.');
  var all = [], from = 0, size = 1000;
  while (true) {
    var res = UrlFetchApp.fetch(url + '/rest/v1/ledger?select=*&order=entry_date.asc,id.asc', {
      headers: { apikey: key, Authorization: 'Bearer ' + key, 'Range-Unit': 'items', Range: from + '-' + (from + size - 1) },
      muteHttpExceptions: true
    });
    if (res.getResponseCode() >= 300) throw new Error('Supabase said ' + res.getResponseCode() + ': ' + res.getContentText());
    var part = JSON.parse(res.getContentText());
    all = all.concat(part);
    if (part.length < size) break;
    from += size;
  }
  return all;
}

/* ------------------------------ pure logic (testable) ------------------------------ */

function round2_(n) { return Math.round(n * 100) / 100; }

// "2026-10-14" -> "2026-27"   (school year runs September to August)
function fyLabel_(dateStr) {
  var y = Number(dateStr.slice(0, 4)), m = Number(dateStr.slice(5, 7));
  var start = m >= FY_START_MONTH ? y : y - 1;
  return start + '-' + ('0' + ((start + 1) % 100)).slice(-2);
}

// rows must be sorted by date then id. Returns {order:[labels], years:{label:{...}}}
function buildYears_(rows) {
  var years = {}, order = [], bal = 0;
  rows.forEach(function (r) {
    var fy = fyLabel_(r.entry_date);
    if (!years[fy]) {
      years[fy] = { label: fy, open: bal, close: bal, credits: 0, debits: 0, rows: [], cats: {} };
      order.push(fy);
    }
    var y = years[fy];
    var cr = Number(r.credit) || 0, db = Number(r.debit) || 0;
    bal = round2_(bal + cr - db);
    y.credits = round2_(y.credits + cr);
    y.debits = round2_(y.debits + db);
    y.close = bal;
    var c = r.category || 'Other';
    if (!y.cats[c]) y.cats[c] = { debit: 0, credit: 0 };
    y.cats[c].debit = round2_(y.cats[c].debit + db);
    y.cats[c].credit = round2_(y.cats[c].credit + cr);
    y.rows.push([
      r.entry_date, safe_(r.description), safe_(r.category), safe_(r.event_name || ''),
      db > 0 ? db : '', cr > 0 ? cr : '', bal,
      safe_(r.reference || ''), safe_(r.receipt_ref || ''), safe_(r.note || '')
    ]);
  });
  return { order: order, years: years };
}

// Stop text like "=1+1" from being run as a formula inside the sheet
function safe_(v) {
  v = String(v == null ? '' : v);
  return /^[=+\-@]/.test(v) ? "'" + v : v;
}

/* ------------------------------ writing to the sheet ------------------------------ */

function getOrCreate_(ss, name) {
  return ss.getSheetByName(name) || ss.insertSheet(name);
}

function writeYearSheet_(ss, y) {
  var sh = getOrCreate_(ss, 'FY ' + y.label);
  sh.clear();
  var out = [HEADERS];
  var carry = ['', 'Carried forward from last year', '', '', '', '', y.open, '', '', ''];
  out.push(carry);
  y.rows.forEach(function (r) { out.push(r); });
  var last = out.length;
  var totals = ['', 'TOTALS', '', '', '=SUM(E3:E' + last + ')', '=SUM(F3:F' + last + ')', y.close, '', '', ''];
  out.push(totals);

  sh.getRange(1, 1, out.length, HEADERS.length).setValues(out);
  sh.getRange(1, 1, 1, HEADERS.length).setFontWeight('bold').setBackground('#1f2a44').setFontColor('#ffffff');
  sh.getRange(out.length, 1, 1, HEADERS.length).setFontWeight('bold');
  sh.getRange(2, 1, 1, HEADERS.length).setFontStyle('italic');
  sh.getRange(2, 5, out.length - 1, 3).setNumberFormat('$#,##0.00');
  sh.setFrozenRows(1);
  sh.setColumnWidth(2, 340);
  sh.setColumnWidth(4, 160);
  sh.setColumnWidth(10, 220);
}

function writeSummary_(ss, data) {
  var sh = getOrCreate_(ss, 'Summary');
  sh.clear();
  var out = [['School year', 'Opening balance', 'Credits in', 'Debits out', 'Closing balance']];
  data.order.forEach(function (fy) {
    var y = data.years[fy];
    out.push(['FY ' + fy, y.open, y.credits, y.debits, y.close]);
  });
  var r1 = out.length;
  sh.getRange(1, 1, r1, 5).setValues(out);
  sh.getRange(1, 1, 1, 5).setFontWeight('bold').setBackground('#1f2a44').setFontColor('#ffffff');
  sh.getRange(2, 2, r1 - 1, 4).setNumberFormat('$#,##0.00');

  var cat = [['School year', 'Category', 'Debits out', 'Credits in']];
  data.order.forEach(function (fy) {
    var cats = data.years[fy].cats;
    Object.keys(cats).sort().forEach(function (c) {
      cat.push(['FY ' + fy, c, cats[c].debit, cats[c].credit]);
    });
  });
  var start = r1 + 3;
  sh.getRange(start - 1, 1).setValue('By category').setFontWeight('bold');
  sh.getRange(start, 1, cat.length, 4).setValues(cat);
  sh.getRange(start, 1, 1, 4).setFontWeight('bold').setBackground('#1f2a44').setFontColor('#ffffff');
  sh.getRange(start + 1, 3, cat.length - 1, 2).setNumberFormat('$#,##0.00');
  sh.setColumnWidth(1, 130);
  sh.setColumnWidth(2, 200);
  sh.setFrozenRows(1);
}
