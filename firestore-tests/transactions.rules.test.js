import { test, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { setDoc, getDoc, deleteDoc, doc } from 'firebase/firestore';

let env;
// Bentuk = TransactionModel.toFirestore() (Task 7).
const biasa = (id = 'uuid-1') => ({
  id, amount: 30000, category: 'food', type: 'expense', note: null,
  date: '2026-09-24T12:00:00.000', isFixed: false, isSynced: true,
  createdAt: '2026-09-24T12:00:00.000', updatedAt: '2026-09-24T12:00:00.000', goalId: null,
});
const tertaut = (splitId = 's1') => ({ ...biasa(`split_${splitId}`), sourceSplitId: splitId });
// ctx.firestore() hanya boleh dipanggil sekali per konteks (kalau diulang: "Firestore has already been started").
const dbCache = new WeakMap();
const dbOf = (ctx) => { if (!dbCache.has(ctx)) dbCache.set(ctx, ctx.firestore()); return dbCache.get(ctx); };
const ref = (ctx, txId, uid = 'u1') => doc(dbOf(ctx), `users/${uid}/transactions/${txId}`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-penyintas',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

test('T15.36 · regresi: transaksi TANPA sourceSplitId lolos create & update persis seperti sebelum A3', async () => {
  const ctx = env.authenticatedContext('u1');
  await assertSucceeds(setDoc(ref(ctx, 'uuid-1'), biasa()));
  await assertSucceeds(setDoc(ref(ctx, 'uuid-1'), { amount: 1 }, { merge: true }));
});

test('T15.37 · transaksi tertaut sah: txId == "split_" + sourceSplitId', async () => {
  await assertSucceeds(setDoc(ref(env.authenticatedContext('u1'), 'split_s1'), tertaut()));
});

test('T15.38 · sourceSplitId bukan string ditolak', async () => {
  await assertFails(setDoc(ref(env.authenticatedContext('u1'), 'split_s1'), { ...tertaut(), sourceSplitId: 1 }));
});

test('T15.39 · sourceSplitId > 64 karakter ditolak', async () => {
  const id = 'a'.repeat(65);
  await assertFails(setDoc(ref(env.authenticatedContext('u1'), `split_${id}`), tertaut(id)));
});

test('T15.40 · txId tak cocok dengan sourceSplitId ditolak', async () => {
  await assertFails(setDoc(ref(env.authenticatedContext('u1'), 'split_s1'), tertaut('s2')));
});

test('T15.41 · update merge pada dokumen tertaut tetap lolos (sourceSplitId lama ikut divalidasi)', async () => {
  const ctx = env.authenticatedContext('u1');
  await setDoc(ref(ctx, 'split_s1'), tertaut());
  await assertSucceeds(setDoc(ref(ctx, 'split_s1'), { category: 'transport' }, { merge: true }));
});

test('T15.42 · delete owner lolos; user lain ditolak read/delete', async () => {
  const owner = env.authenticatedContext('u1');
  await setDoc(ref(owner, 'split_s1'), tertaut());
  const lain = env.authenticatedContext('u2');
  await assertFails(getDoc(ref(lain, 'split_s1')));
  await assertFails(deleteDoc(ref(lain, 'split_s1')));
  await assertSucceeds(deleteDoc(ref(owner, 'split_s1')));
});
