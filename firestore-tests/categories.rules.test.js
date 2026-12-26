import { test, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import { setDoc, getDoc, doc, deleteDoc } from 'firebase/firestore';

let env;

// Bentuk dok sesuai CategoryModel.toFirestore() (Dart).
const valid = (ubah = {}) => ({
  slug: 'kursus',
  label: 'Kursus',
  iconSlug: 'school',
  type: 'expense',
  isLimitable: true,
  sortOrder: 100,
  updatedAt: Date.now(),
  ...ubah,
});
const tanpa = (field) => {
  const d = valid();
  delete d[field];
  return d;
};
const ref = (ctx, uid = 'u1') =>
  doc(ctx.firestore(), `users/${uid}/categories/kursus`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-penyintas',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

test('kategori: pemilik boleh membuat, membaca, mengubah, menghapus', async () => {
  const r = ref(env.authenticatedContext('u1'));
  await assertSucceeds(setDoc(r, valid()));
  await assertSucceeds(getDoc(r));
  await assertSucceeds(setDoc(r, { label: 'Les' }, { merge: true }));
  await assertSucceeds(deleteDoc(r));
});

for (const [nama, isi] of [
  ['iconSlug null', valid({ iconSlug: null })],
  ['tanpa iconSlug', tanpa('iconSlug')],
  ['field tambahan', valid({ fieldBaru: 1 })],
  ['type income', valid({ type: 'income' })],
  ['label panjang (dibatasi klien, bukan rules)', valid({ label: 'a'.repeat(200) })],
]) {
  test(`kategori: boleh — ${nama}`, async () => {
    await assertSucceeds(setDoc(ref(env.authenticatedContext('u1')), isi));
  });
}

for (const [nama, isi] of [
  ['slug berbeda dari ID', valid({ slug: 'lain' })],
  ['label kosong', valid({ label: '' })],
  ['label bukan teks', valid({ label: 7 })],
  ['type tidak dikenal', valid({ type: 'x' })],
  ['isLimitable teks', valid({ isLimitable: 'ya' })],
  ['sortOrder teks', valid({ sortOrder: '100' })],
  ['iconSlug angka', valid({ iconSlug: 3 })],
  ['tanpa updatedAt', tanpa('updatedAt')],
]) {
  test(`kategori: ditolak — ${nama}`, async () => {
    await assertFails(setDoc(ref(env.authenticatedContext('u1')), isi));
  });
}

test('kategori: uid lain ditolak menulis, membaca, menghapus', async () => {
  const r = ref(env.authenticatedContext('u2'), 'u1');
  await assertFails(setDoc(r, valid()));
  await assertFails(getDoc(r));
  await assertFails(deleteDoc(r));
});

test('kategori: tanpa login ditolak', async () => {
  const r = ref(env.unauthenticatedContext(), 'u1');
  await assertFails(setDoc(r, valid()));
  await assertFails(getDoc(r));
});
