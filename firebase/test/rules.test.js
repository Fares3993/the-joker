import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import { assertFails as no, assertSucceeds as yes, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, collection, deleteDoc, deleteField, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where, writeBatch } from 'firebase/firestore';

const now = serverTimestamp;
let env;
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-joker', firestore: {
    rules: readFileSync('../firestore.rules', 'utf8').replace('OWNER_EMAIL@gmail.com', 'owner@gmail.com') } });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const as = (uid, email, t = 100, provider = 'google.com') =>
  env.authenticatedContext(uid, { email, email_verified: true, auth_time: t, firebase: { sign_in_provider: provider } }).firestore();
const owner = () => as('own', 'owner@gmail.com');
const ali = (t = 100) => as('ali', 'ali@gmail.com', t);
const raw = (f) => env.withSecurityRulesDisabled((c) => f(c.firestore()));
const D1 = 'device-one', D2 = 'device-two';

const user = (x = {}) => ({ email: 'ali@gmail.com', full_name: 'Ali Omar Said', phone: null, created_at: now(), ...x });
const request = (dev, x = {}) => ({ email: 'ali@gmail.com', full_name: 'Ali Omar Said', phone: null, device_id: dev, device_name: 'P', new_device: false, status: 'pending', created_at: now(), ...x });
const code = (dev, c, x = {}) => ({ code: c, prev: [], device_id: dev, period: 30, issued_at: now(), ...x });
const guess = (db, g, n = 1) => setDoc(doc(db, 'attempts/ali'), { guess: g, n, at: now() });
function enter(db, dev, t) {
  const b = writeBatch(db);
  b.set(doc(db, 'devices/ali'), { device_id: dev, session: t });
  b.update(doc(db, 'users/ali'), { session: t, device_name: 'P', activated_at: now(), last_seen: now() });
  for (const c of ['requests', 'codes', 'attempts']) b.delete(doc(db, c + '/ali'));
  return b.commit();
}
async function join(dev = D1, t = 100, isNew = false) {
  const db = ali(t);
  if (!isNew) await yes(setDoc(doc(db, 'users/ali'), user()));
  await yes(setDoc(doc(db, 'requests/ali'), request(dev, { new_device: isNew })));
  await yes(updateDoc(doc(owner(), 'requests/ali'), { status: 'approved' }));
  await yes(setDoc(doc(owner(), 'codes/ali'), code(dev, '123456')));
  await yes(guess(db, '123456'));
  await yes(enter(db, dev, t));
}
const content = (db, level = 1) => getDoc(doc(db, `content/${level}/lessons/x`));

test('registration needs a Google account and a triple name', async () => {
  await no(setDoc(doc(as('ali', 'ali@gmail.com', 1, 'password'), 'users/ali'), user()));
  await no(setDoc(doc(ali(), 'users/ali'), user({ full_name: 'Ali Omar' })));
  await no(setDoc(doc(ali(), 'users/ali'), user({ email: 'x@gmail.com' })));
  await no(setDoc(doc(ali(), 'users/ali'), user({ session: 100 })));
  await no(setDoc(doc(ali(), 'users/other'), user()));
  await yes(setDoc(doc(ali(), 'users/ali'), user({ full_name: 'علي محمد حسن' })));
});
test('approved code lets one phone in and is then gone', async () => {
  await no(content(ali()));
  await join();
  await yes(content(ali()));
  await no(content(ali(101)));
  await raw(async (d) => assert(!(await getDoc(doc(d, 'codes/ali'))).exists()));
});
test('no entry without approval, or with a wrong, expired or uncounted code', async () => {
  const db = ali();
  await yes(setDoc(doc(db, 'users/ali'), user()));
  await yes(setDoc(doc(db, 'requests/ali'), request(D1)));
  await yes(guess(db, '123456'));
  await no(enter(db, D1, 100));
  await yes(setDoc(doc(owner(), 'codes/ali'), code(D1, '123456')));
  await no(enter(db, D1, 100)); // still pending
  await no(updateDoc(doc(db, 'requests/ali'), { status: 'approved' }));
  await yes(updateDoc(doc(owner(), 'requests/ali'), { status: 'approved' }));
  await no(enter(db, D2, 100)); // other phone
  await yes(guess(db, '000000', 2));
  await no(enter(db, D1, 100));
  const b = writeBatch(db); // guess smuggled into the same batch
  b.set(doc(db, 'attempts/ali'), { guess: '123456', n: 3, at: now() });
  b.set(doc(db, 'devices/ali'), { device_id: D1, session: 100 });
  await no(b.commit());
  await yes(guess(db, '123456', 3));
  await raw((d) => updateDoc(doc(d, 'codes/ali'), { issued_at: Timestamp.fromMillis(Date.now() - 31000) }));
  await no(enter(db, D1, 100));
  await yes(guess(db, '123456', 2)); // late, not wrong: given back
  await raw((d) => updateDoc(doc(d, 'codes/ali'), { issued_at: Timestamp.fromMillis(Date.now() - 20000) }));
  await yes(enter(db, D1, 100));
});
test('guessing is limited to 5, then 2 minutes', async () => {
  const db = ali();
  await yes(setDoc(doc(db, 'users/ali'), user()));
  await yes(setDoc(doc(db, 'requests/ali'), request(D1)));
  await yes(setDoc(doc(owner(), 'codes/ali'), code(D1, '123456')));
  await no(guess(db, '000000', 0));
  for (let i = 1; i <= 5; i++) await yes(guess(db, '00000' + i, i));
  await no(guess(db, '000006', 6));
  await no(guess(db, '123456', 1));
  await no(guess(db, '000005', 4)); // wrong ones are not given back
  await no(deleteDoc(doc(db, 'attempts/ali')));
  await raw((d) => updateDoc(doc(d, 'attempts/ali'), { at: Timestamp.fromMillis(Date.now() - 121000) }));
  await yes(guess(db, '123456', 1));
});
test('same phone signs in again freely; a second phone needs approval and replaces the first', async () => {
  await join();
  const again = ali(200), b = writeBatch(again);
  b.set(doc(again, 'devices/ali'), { device_id: D1, session: 200 });
  b.update(doc(again, 'users/ali'), { session: 200, last_seen: now() });
  await yes(b.commit());
  await yes(content(again));
  await no(setDoc(doc(ali(300), 'devices/ali'), { device_id: D2, session: 300 }));
  await no(setDoc(doc(ali(300), 'devices/ali'), { device_id: D1, session: 200 })); // someone else's session
  await no(getDoc(doc(ali(300), 'devices/ali'))); // cannot learn the first phone's ID
  await no(updateDoc(doc(ali(300), 'users/ali'), { session: 300, last_seen: now() }));
  await no(content(ali(300)));
  await no(setDoc(doc(ali(300), 'requests/ali'), request(D2))); // must admit it is a new phone
  await join(D2, 300, true);
  await yes(content(ali(300)));
  await no(content(again));
});
test('a declined request cannot be reset from the same phone', async () => {
  const db = ali();
  await yes(setDoc(doc(db, 'users/ali'), user()));
  await yes(setDoc(doc(db, 'requests/ali'), request(D1)));
  await yes(updateDoc(doc(owner(), 'requests/ali'), { status: 'rejected' }));
  await no(setDoc(doc(db, 'requests/ali'), request(D1)));
  await no(deleteDoc(doc(db, 'requests/ali')));
});
test('students cannot read or change admin data', async () => {
  await join();
  const db = ali();
  await no(getDoc(doc(db, 'codes/ali')));
  for (const c of ['users', 'requests', 'codes', 'devices', 'attempts', 'blocks', 'blocked_devices', 'admins', 'settings']) await no(getDocs(collection(db, c)));
  await no(getDoc(doc(db, 'users/own')));
  await no(getDoc(doc(db, 'owner/probe')));
  await no(setDoc(doc(db, 'codes/ali'), code(D1, '1')));
  await no(setDoc(doc(db, 'admins/ali@gmail.com'), {}));
  await no(setDoc(doc(db, 'settings/otp'), { period: 60 }));
  await no(setDoc(doc(db, 'content/1'), {}));
  await no(setDoc(doc(db, 'releases/9'), { version_code: 9, url: 'https://x', sha256: 'a'.repeat(64), mandatory: true }));
  await no(deleteDoc(doc(db, 'users/ali')));
  await no(updateDoc(doc(db, 'users/ali'), { full_name: 'A B C' }));
  await no(setDoc(doc(db, 'devices/ali'), { device_id: D2, session: 100 }));
});
test('block works at once, on the Gmail and on the phone', async () => {
  await join();
  await yes(setDoc(doc(owner(), 'blocks/ali@gmail.com'), { devices: [D1] }));
  await no(content(ali()));
  await no(setDoc(doc(ali(), 'devices/ali'), { device_id: D1, session: 100 }));
  await yes(getDoc(doc(ali(), 'blocks/ali@gmail.com')));
  await no(getDoc(doc(as('b', 'b@gmail.com'), 'blocks/ali@gmail.com')));
  await yes(deleteDoc(doc(owner(), 'users/ali')));
  await no(setDoc(doc(ali(), 'users/ali'), user())); // survives deletion
  await yes(setDoc(doc(owner(), 'blocked_devices/' + D1), {}));
  const b = as('b', 'b@gmail.com');
  await yes(setDoc(doc(b, 'users/b'), user({ email: 'b@gmail.com' })));
  await no(setDoc(doc(b, 'requests/b'), request(D1, { email: 'b@gmail.com' })));
  await no(deleteDoc(doc(ali(), 'blocks/ali@gmail.com')));
});
test('delete erases the student, who can register again', async () => {
  await join();
  const o = owner(), b = writeBatch(o);
  for (const c of ['users', 'devices', 'requests', 'codes', 'attempts']) b.delete(doc(o, c + '/ali'));
  await yes(b.commit());
  await no(content(ali()));
  await yes(setDoc(doc(ali(), 'users/ali'), user()));
});
test('second admin: full panel, but cannot touch admins or the owner', async () => {
  const f = as('f', 'Friend@gmail.com');
  await no(getDocs(collection(f, 'users')));
  await no(setDoc(doc(owner(), 'admins/Friend@gmail.com'), {}));
  await yes(setDoc(doc(owner(), 'admins/friend@gmail.com'), {}));
  await yes(getDocs(collection(f, 'users')));
  await yes(content(f));
  await no(setDoc(doc(f, 'admins/x@gmail.com'), {}));
  await no(deleteDoc(doc(f, 'admins/friend@gmail.com')));
  await no(setDoc(doc(f, 'blocks/owner@gmail.com'), {}));
  await no(setDoc(doc(owner(), 'blocks/friend@gmail.com'), {}));
  await no(getDoc(doc(as('f', 'friend@gmail.com', 1, 'password'), 'admins/friend@gmail.com')));
  await yes(deleteDoc(doc(owner(), 'admins/friend@gmail.com')));
  await no(getDocs(collection(f, 'users')));
});
test('releases are public to read, admin-only to write', async () => {
  const r = { version_code: 2, version_name: '1.1', url: 'https://x/a.apk', sha256: 'a'.repeat(64), notes: '', mandatory: false };
  await yes(setDoc(doc(owner(), 'releases/2'), r));
  await no(setDoc(doc(owner(), 'releases/3'), r));
  await no(setDoc(doc(owner(), 'releases/2'), { ...r, url: 'https://evil' }));
  await yes(updateDoc(doc(owner(), 'releases/2'), { mandatory: true }));
  await yes(getDocs(collection(env.unauthenticatedContext().firestore(), 'releases')));
  await no(getDocs(collection(env.unauthenticatedContext().firestore(), 'users')));
});
test('student numbers: 1000, 1001, …, once each, by admins only', async () => {
  await join();
  const give = (db, uid, no) => {
    const b = writeBatch(db);
    b.set(doc(db, 'settings/ids'), { last: no });
    b.update(doc(db, 'users/' + uid), { student_no: no });
    return b.commit();
  };
  await no(give(ali(), 'ali', 1000));
  await no(updateDoc(doc(ali(), 'users/ali'), { student_no: 1 }));
  const b = as('b', 'b@gmail.com');
  await no(setDoc(doc(b, 'users/b'), user({ email: 'b@gmail.com', student_no: 1000 })));
  await yes(setDoc(doc(b, 'users/b'), user({ email: 'b@gmail.com' })));
  await no(give(owner(), 'ali', 7));
  await no(updateDoc(doc(owner(), 'users/ali'), { student_no: 1000 })); // without the counter
  await yes(give(owner(), 'ali', 1000));
  await no(give(owner(), 'b', 1000)); // taken
  await no(give(owner(), 'ali', 1001)); // already has one
  await yes(give(owner(), 'b', 1001));
  await no(updateDoc(doc(owner(), 'users/b'), { full_name: 'X Y Z' }));
  await yes(updateDoc(doc(ali(), 'users/ali'), { session: 100, last_seen: now() })); // still works with a number
});
test('only an admin can allow a student screenshots', async () => {
  await join();
  await no(updateDoc(doc(ali(), 'users/ali'), { screenshots: true }));
  await no(updateDoc(doc(ali(), 'users/ali'), { screenshots: true, session: 100, last_seen: now() }));
  await no(updateDoc(doc(owner(), 'users/ali'), { screenshots: 'yes' }));
  await yes(updateDoc(doc(owner(), 'users/ali'), { screenshots: true }));
  await yes(updateDoc(doc(ali(), 'users/ali'), { session: 100, last_seen: now() }));
  await yes(updateDoc(doc(owner(), 'users/ali'), { screenshots: false }));
});
test('a student opens only the levels an admin opened', async () => {
  await join();
  const set = (db, levels) => updateDoc(doc(db, 'users/ali'), { levels });
  await yes(content(ali(), 1));
  await no(content(ali(), 2));
  await no(content(ali(), 'x'));
  await no(set(ali(), [1, 2]));
  await no(set(owner(), 'all'));
  await yes(set(owner(), [2, 12]));
  await yes(content(ali(), 2));
  await yes(content(ali(), 12));
  await no(content(ali(), 1)); // closed again
  await yes(set(owner(), []));
  await no(content(ali(), 2));
  await yes(content(owner(), 7));
  await yes(updateDoc(doc(ali(), 'users/ali'), { session: 100, last_seen: now() }));
});
test('only admins change the levels, and IDs never go back', async () => {
  await join();
  const course = (last) => ({ last, items: [{ id: 1, name: 'Roots' }] });
  const at = (db) => doc(db, 'settings/levels');
  await no(setDoc(at(ali()), course(12)));
  await yes(setDoc(at(owner()), course(13)));
  await no(setDoc(at(owner()), course(12)));
  await no(setDoc(at(owner()), { last: 14, items: 'x' }));
  await yes(getDoc(at(ali())));
});
test('progress records: admins write, a student reads only their own', async () => {
  await join();
  const sheet = (x = {}) => ({ uid: 'ali', level: 1, lectures: { 1: { grades: { exam: 40 } } }, ...x });
  const mine = (db) => getDocs(query(collection(db, 'sheets'), where('uid', '==', 'ali')));
  await yes(getDoc(doc(ali(), 'sheets/ali_1'))); // not there yet
  await no(setDoc(doc(ali(), 'sheets/ali_1'), sheet()));
  await no(setDoc(doc(owner(), 'sheets/ali_2'), sheet()));
  await yes(setDoc(doc(owner(), 'sheets/ali_1'), sheet(), { merge: true }));
  await yes(setDoc(doc(owner(), 'sheets/bob_1'), sheet({ uid: 'bob' })));
  await yes(getDoc(doc(ali(), 'sheets/ali_1')));
  await yes(mine(ali()));
  await no(getDoc(doc(ali(), 'sheets/bob_1')));
  await no(getDocs(collection(ali(), 'sheets')));
  await no(getDoc(doc(ali(101), 'sheets/ali_1'))); // another phone
  // Holes: only admins make or remove them.
  const hole = (h) => ({ uid: 'ali', level: 1, lectures: { 1: { holes: { 7: h } } } });
  await no(setDoc(doc(ali(), 'sheets/ali_1'), hole({ points: 5, at: [500, 600] }), { merge: true }));
  await yes(setDoc(doc(owner(), 'sheets/ali_1'), hole({ points: 20, at: [500, 600, 700, 800] }), { merge: true }));
  await no(setDoc(doc(ali(), 'sheets/ali_1'), hole(deleteField()), { merge: true }));
  await no(updateDoc(doc(ali(), 'sheets/ali_1'), { 'lectures.1.holes': {} }));
  await no(updateDoc(doc(ali(), 'sheets/ali_1'), { 'lectures.1.holes.7.points': 5 }));
  await yes(setDoc(doc(owner(), 'sheets/ali_1'), hole(deleteField()), { merge: true }));
  await no(deleteDoc(doc(ali(), 'sheets/ali_1')));
});
test('a student suggests grades; only an admin can make them count', async () => {
  await join();
  const change = (x = {}) => ({ uid: 'ali', email: 'ali@gmail.com', full_name: 'Ali Omar Said', student_no: null, level: 1, lecture: 2, grades: { exam: 45.5, buzz: null }, status: 'pending', at: now(), ...x });
  const put = (x, id = 'ali_1_2', db = ali()) => setDoc(doc(db, 'grade_changes/' + id), change(x));
  await no(put({ grades: { exam: 51 } }));
  await no(put({ grades: { exam: -1 } }));
  await no(put({ grades: { exam: '40' } }));
  await no(put({ grades: { other: 1 } }));
  await no(put({ grades: {} }));
  await no(put({ holes: { 7: null } })); // nor through a suggestion
  await no(put({ grades: { exam: 40, holes: 0 } }));
  await no(put({ status: 'approved' }));
  await no(put({ student_no: 1000 }));
  await no(put({ full_name: 'Other Name Here' }));
  await no(put({}, 'ali_1_3'));
  await no(put({ level: 2 }, 'ali_2_2')); // closed level
  await no(put({}, 'ali_1_2', ali(101)));
  await yes(put({}));
  await yes(put({ grades: { exam: 50, conversation: 50, performance: 100, translation: 50, buzz: 9, homework: 9, extra: 9 } }));
  const q = (db) => getDocs(query(collection(db, 'grade_changes'), where('uid', '==', 'ali'), where('level', '==', 1)));
  await yes(q(ali()));
  await no(getDocs(collection(ali(), 'grade_changes')));
  await no(q(as('bob', 'bob@gmail.com')));
  await yes(getDocs(query(collection(owner(), 'grade_changes'), where('status', '==', 'pending'))));
  await no(updateDoc(doc(owner(), 'grade_changes/ali_1_2'), { grades: { exam: 1 } }));
  await yes(updateDoc(doc(owner(), 'grade_changes/ali_1_2'), { status: 'declined' }));
  await no(deleteDoc(doc(as('bob', 'bob@gmail.com'), 'grade_changes/ali_1_2')));
  await yes(deleteDoc(doc(ali(), 'grade_changes/ali_1_2')));
  await yes(put({}));
  const o = owner(), b = writeBatch(o);
  b.set(doc(o, 'sheets/ali_1'), { uid: 'ali', level: 1, lectures: { 2: { grades: { exam: 45.5 } } } }, { merge: true });
  b.delete(doc(o, 'grade_changes/ali_1_2'));
  await yes(b.commit());
});
test('students read the ranking, only admins write it', async () => {
  await no(getDoc(doc(ali(), 'ranks/1'))); // not let in yet
  await join();
  const line = { entries: { ali: { name: 'Ali Omar Said', student_no: 1000, points: 9 } } };
  await no(setDoc(doc(ali(), 'ranks/1'), line));
  await yes(setDoc(doc(owner(), 'ranks/1'), line, { merge: true }));
  await yes(getDoc(doc(ali(), 'ranks/1')));
  await no(getDoc(doc(ali(101), 'ranks/1'))); // another phone
  await yes(getDocs(collection(owner(), 'ranks')));
});
