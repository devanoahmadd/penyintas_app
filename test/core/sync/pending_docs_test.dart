import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';

import '../../helpers/antrean.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('pendingDocIds: hanya koleksi yang diminta, semua operasi', () async {
    await sisipAntrean(db, 'users/u1/goals/a', SyncOperation.create);
    await sisipAntrean(db, 'users/u1/goals/b', SyncOperation.update);
    await sisipAntrean(db, 'users/u1/goals/c', SyncOperation.delete);
    await sisipAntrean(db, 'users/u1/goals2/d', SyncOperation.create);
    await sisipAntrean(db, 'users/u2/goals/e', SyncOperation.create);
    expect(await pendingDocIds(db, 'users/u1/goals'), {'a', 'b', 'c'});
  });

  test('uid bergaris bawah tidak dibaca sebagai wildcard', () async {
    await sisipAntrean(db, 'users/uX1/goals/a', SyncOperation.create);
    await sisipAntrean(db, 'users/U_1/goals/b', SyncOperation.create);
    expect(await pendingDocIds(db, 'users/u_1/goals'), isEmpty);
  });
}
