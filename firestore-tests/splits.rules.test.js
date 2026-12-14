import { test, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { setDoc, getDoc, deleteDoc, doc, serverTimestamp, Timestamp } from 'firebase/firestore';

let env;
const kontrak = JSON.parse(readFileSync('./split_contract_fixtures.json', 'utf8'));

// V5 — SyncDispatcher menyisipkan serverUpdatedAt = serverTimestamp() pada setiap
// set dokumen split; rules mewajibkan == request.time. Semua tulisan split di test
// memakai helper ini agar penolakan yang diuji = penolakan yang DIMAKSUD.
const simpan = (r, data) => setDoc(r, { ...data, serverUpdatedAt: serverTimestamp() });

// Bentuk = SplitModel.toFirestore() (Task 9) + payload codec v1 (Task 5).
const rata = (id = 's1') => ({
  id, title: 'Warung', dayKey: 20260924, mode: 'equal', total: 90000, myShare: 30000, paidByMe: true,
  createdAt: 1790000000000, updatedAt: 1790000000000,
  payload: {
    v: 1, currency: 'IDR', payerId: 'p1',
    participants: [
      { id: 'p1', name: '', isMe: true, sharing: true },
      { id: 'p2', name: 'Raka', isMe: false, sharing: true },
      { id: 'p3', name: 'Sinta', isMe: false, sharing: true },
    ],
    items: [], equalTotal: 90000, taxBp: 0, serviceBp: 0, discount: 0, totalOverride: null,
    result: { cv: 1, grandTotal: 90000, shares: { p1: 30000, p2: 30000, p3: 30000 }, meName: 'Devano' },
  },
});
const perItem = (id = 's2') => ({
  id, title: '', dayKey: 20260924, mode: 'itemized', total: 34965, myShare: 29138, paidByMe: true,
  createdAt: 1790000000000, updatedAt: 1790000000000,
  payload: {
    v: 1, currency: 'IDR', payerId: 'p1',
    participants: [
      { id: 'p1', name: '', isMe: true, sharing: true },
      { id: 'p2', name: 'Raka', isMe: false, sharing: true },
    ],
    items: [
      { id: 'i1', name: 'Nasi goreng', amount: 25000, assignees: ['p1'] },
      { id: 'i2', name: 'Es teh', amount: 5000, assignees: ['p2'] },
    ],
    equalTotal: null, taxBp: 1100, serviceBp: 500, discount: 0, totalOverride: null,
    result: { cv: 1, grandTotal: 34965, shares: { p1: 29138, p2: 5827 }, meName: 'Devano' },
  },
});
// ctx.firestore() hanya boleh dipanggil sekali per konteks (kalau diulang: "Firestore has already been started").
const dbCache = new WeakMap();
const dbOf = (ctx) => { if (!dbCache.has(ctx)) dbCache.set(ctx, ctx.firestore()); return dbCache.get(ctx); };
const ref = (ctx, uid = 'u1', id = 's1') => doc(dbOf(ctx), `users/${uid}/splits/${id}`);
const ubah = (base, f) => { const d = structuredClone(base); f(d); return d; };
const banyak = (n, f) => Array.from({ length: n }, (_, i) => f(i));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-penyintas',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

test('T15.2 · owner create Rata & Per item sah', async () => {
  const ctx = env.authenticatedContext('u1');
  await assertSucceeds(simpan(ref(ctx), rata()));
  await assertSucceeds(simpan(ref(ctx, 'u1', 's2'), perItem()));
});

test('T15.3 · owner read/delete boleh; user lain ditolak read & write', async () => {
  const owner = env.authenticatedContext('u1');
  await simpan(ref(owner), rata());
  await assertSucceeds(getDoc(ref(owner)));
  const lain = env.authenticatedContext('u2');
  await assertFails(getDoc(ref(lain, 'u1')));
  await assertFails(simpan(ref(lain, 'u1', 's9'), rata('s9')));
  await assertSucceeds(deleteDoc(ref(owner)));
});

test('T15.4 · id ≠ splitId ditolak', async () => {
  await assertFails(simpan(ref(env.authenticatedContext('u1'), 'u1', 's1'), rata('lain')));
});

const tolak = {
  'title 241 karakter': (d) => { d.title = 'a'.repeat(241); },
  'dayKey < 20200101': (d) => { d.dayKey = 20191231; },
  'dayKey > 21001231': (d) => { d.dayKey = 21010101; },
  'dayKey string': (d) => { d.dayKey = '20260924'; },
  'mode asing': (d) => { d.mode = 'x'; },
  'total 0': (d) => { d.total = 0; d.payload.result.grandTotal = 0; },
  'total > 10⁹': (d) => { d.total = 1000000001; d.payload.result.grandTotal = 1000000001; },
  'total pecahan': (d) => { d.total = 1.5; d.payload.result.grandTotal = 1.5; },
  'myShare > total': (d) => { d.myShare = 90001; },
  'myShare negatif': (d) => { d.myShare = -1; },
  'paidByMe string': (d) => { d.paidByMe = 'true'; },
  'createdAt string': (d) => { d.createdAt = '2026'; },
  'payload hilang': (d) => { delete d.payload; },
  'payload string': (d) => { d.payload = '{}'; },
  'participants 1': (d) => { d.payload.participants = d.payload.participants.slice(0, 1); },
  'participants 21': (d) => { d.payload.participants = banyak(21, (i) => ({ id: `q${i}`, name: `Q${i}`, isMe: i === 0, sharing: true })); },
  'items 101 (Per item)': (d) => { d.mode = 'itemized'; d.payload.equalTotal = null; d.payload.items = banyak(101, (i) => ({ id: `i${i}`, name: 'x', amount: 1, assignees: ['p1'] })); },
  'v = 2': (d) => { d.payload.v = 2; },
  'currency USD': (d) => { d.payload.currency = 'USD'; },
  'taxBp 4001': (d) => { d.payload.taxBp = 4001; },
  'serviceBp -1': (d) => { d.payload.serviceBp = -1; },
  'discount -1': (d) => { d.payload.discount = -1; },
  'totalOverride 0': (d) => { d.payload.totalOverride = 0; },
  'totalOverride > 10⁹': (d) => { d.payload.totalOverride = 1000000001; },
  'kunci totalOverride hilang': (d) => { delete d.payload.totalOverride; },
  'result.grandTotal ≠ total': (d) => { d.payload.result.grandTotal = 89999; },
  'Rata berisi item': (d) => { d.payload.items = [{ id: 'i1', name: 'x', amount: 1, assignees: ['p1'] }]; },
  'Rata equalTotal null': (d) => { d.payload.equalTotal = null; },
  'mode itemized tapi equalTotal terisi': (d) => { d.mode = 'itemized'; },
  'mode itemized tanpa item': (d) => { d.mode = 'itemized'; d.payload.equalTotal = null; },
};
let nomor = 5;
for (const [nama, f] of Object.entries(tolak)) {
  const id = `T15.${nomor++}`;
  test(`${id} · ditolak: ${nama}`, async () => {
    await assertFails(simpan(ref(env.authenticatedContext('u1')), ubah(rata(), f)));
  });
}
// nomor kini 35 (30 kasus: T15.5 … T15.34)

test('T15.35 · KONTRAK C2: setiap dokumen batas buatan writer LOLOS rules', async () => {
  const ctx = env.authenticatedContext('u1');
  for (const f of kontrak) {
    await assertSucceeds(simpan(ref(ctx, 'u1', f.docId), f.data), f.nama);
  }
});

test('T15.43 · V5: serverUpdatedAt wajib == request.time — jam klien & field hilang ditolak', async () => {
  const ctx = env.authenticatedContext('u1');
  await assertFails(setDoc(ref(ctx), { ...rata(), serverUpdatedAt: Timestamp.fromMillis(1790000000000) }));
  await assertFails(setDoc(ref(ctx), rata()));
  await assertSucceeds(simpan(ref(ctx), rata()));
});

test('T15.44 · discount negatif ditolak juga saat totalOverride aktif (rules tak bergantung override)', async () => {
  const ctx = env.authenticatedContext('u1');
  const dok = ubah(rata(), (d) => {
    d.mode = 'itemized';
    d.payload.equalTotal = null;
    d.payload.items = [{ id: 'i1', name: 'x', amount: 61000, assignees: ['p1'] }];
    d.payload.totalOverride = 61000;
    d.payload.discount = -1;
    d.total = 61000; d.myShare = 20000; d.payload.result.grandTotal = 61000;
  });
  await assertFails(simpan(ref(ctx), dok));
  // kontrol positif: dokumen yang sama dengan discount 0 sah → penolakan tadi memang karena discount.
  await assertSucceeds(simpan(ref(ctx), ubah(dok, (d) => { d.payload.discount = 0; })));
});
