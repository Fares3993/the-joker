// Optional: e-mails the admins about new requests, even when the app is closed.
// script.google.com > New project > paste this > Deploy > New deployment > Web app
//   Execute as: Me      Who has access: Anyone
// Then build the app with --dart-define=NOTIFY_URL=<the web app address>
const API_KEY = 'PASTE_current_key_FROM_google-services.json';
const ADMINS = ['OWNER_EMAIL@gmail.com']; // add the second admin here too

function doPost(e) {
  const body = JSON.parse(e.postData.contents);
  // Only people really signed in to the app can trigger an e-mail.
  const res = UrlFetchApp.fetch('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=' + API_KEY, {
    method: 'post', contentType: 'application/json',
    payload: JSON.stringify({ idToken: String(body.token) }), muteHttpExceptions: true,
  });
  if (res.getResponseCode() !== 200) return done();
  const user = JSON.parse(res.getContentText()).users[0];

  // One e-mail per person every 10 minutes keeps within the free daily quota.
  const cache = CacheService.getScriptCache();
  if (cache.get(user.localId)) return done();
  cache.put(user.localId, '1', 600);

  const clean = (v) => String(v || '').replace(/[\r\n]+/g, ' ').slice(0, 120);
  MailApp.sendEmail({
    to: ADMINS.join(','),
    subject: 'The Joker: ' + (body.newPhone ? 'new phone request' : 'new join request') + ' from ' + clean(body.name),
    body: [clean(body.name), user.email, clean(body.phone), clean(body.device), '', 'Open The Joker to approve or decline.']
      .filter((x, i) => x || i === 4).join('\n'),
  });
  return done();
}

function done() { return ContentService.createTextOutput('ok'); }
