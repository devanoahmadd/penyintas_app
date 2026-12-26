// Penanda hapus transaksi (`{id, deletedAt, serverUpdatedAt}`) tidak boleh ikut
// terhitung oleh query Cloud Functions, dan pemilik boleh menulisnya.
import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import {
  collection, doc, getDoc, getDocs, limit, query, serverTimestamp, setDoc, where,
} from 'firebase/firestore';

const UID = 'u-penanda';
const HARI_INI = '2026-12-26T00:00:00.000';
const BESOK = '2026-12-27T00:00:00.000';
let env;

const biasa = (id = 't-biasa') => ({
  id, amount: 30000, category: 'food', type: 'expense', note: null,
  date: '2026-12-26T12:00:00.000', isFixed: false, isSynced: true,
  createdAt: '2026-12-26T12:00:00.000', updatedAt: '2026-12-26T12:00:00.000',
  goalCloudId: null, sourceBillCloudId: null, serverUpdatedAt: serverTimestamp(),
});
// Bentuk = yang ditulis SyncDispatcher untuk hapus transaksi (Dart).
const penanda = (id) => ({ id, deletedAt: serverTimestamp(), serverUpdatedAt: serverTimestamp() });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-penyintas',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `users/${UID}/transactions/t-biasa`), biasa());
    await setDoc(doc(db, `users/${UID}/transactions/t-hapus`), penanda('t-hapus'));
  });
});

/// Admin SDK melewati rules, jadi query Functions dijalankan tanpa rules juga.
const jalankan = async (...syarat) => {
  let ids;
  await env.withSecurityRulesDisabled(async (ctx) => {
    const koleksi = collection(ctx.firestore(), `users/${UID}/transactions`);
    assert.equal((await getDocs(koleksi)).size, 2, 'data awal: satu transaksi dan satu penanda');
    ids = (await getDocs(query(koleksi, ...syarat))).docs.map((d) => d.id);
  });
  return ids;
};

test('budget_warning.js: rentang date → penanda tidak ikut', async () => {
  assert.deepEqual(
    await jalankan(where('date', '>=', HARI_INI), where('date', '<', BESOK)), ['t-biasa']);
});

test('budget_limit_warning.js: category + type + date → penanda tidak ikut', async () => {
  assert.deepEqual(
    await jalankan(where('category', '==', 'food'), where('type', '==', 'expense'),
      where('date', '>=', HARI_INI)), ['t-biasa']);
});

// Batasnya teks, sama dengan `date` di dokumen. Query produksi daily_reminder.js
// masih memakai Timestamp dan tidak pernah cocok (#265, butuh deploy Functions);
// test ini menjaga supaya sesudah itu diperbaiki, penanda tetap tidak terhitung.
test('daily_reminder.js: date >= batas + limit(1) → penanda tidak ikut', async () => {
  assert.deepEqual(await jalankan(where('date', '>=', HARI_INI), limit(1)), ['t-biasa']);
});

test('penanda hapus tidak punya date', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = await getDoc(doc(ctx.firestore(), `users/${UID}/transactions/t-hapus`));
    assert.deepEqual(Object.keys(d.data()).sort(), ['deletedAt', 'id', 'serverUpdatedAt']);
  });
});

test('rules: pemilik boleh mengganti transaksi biasa dan split_* dengan penanda', async () => {
  const db = env.authenticatedContext(UID).firestore();
  const t1 = doc(db, `users/${UID}/transactions/t1`);
  const s1 = doc(db, `users/${UID}/transactions/split_s1`);
  await setDoc(t1, biasa('t1'));
  await setDoc(s1, { ...biasa('split_s1'), sourceSplitId: 's1' });
  await assertSucceeds(setDoc(t1, penanda('t1')));
  await assertSucceeds(setDoc(s1, penanda('split_s1')));
});

test('rules: orang lain tidak boleh menulis penanda', async () => {
  const db = env.authenticatedContext('u-lain').firestore();
  await assertFails(setDoc(doc(db, `users/${UID}/transactions/t-biasa`), penanda('t-biasa')));
});
