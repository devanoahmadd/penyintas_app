import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';

import '../../helpers/antrean.dart';

void main() {
  late AppDatabase db;
  late SentPaths sent;
  late PullGuards guards;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    sent = SentPaths(sessionEpoch: () => db.sessionEpoch);
    guards = PullGuards(db: db, sent: sent);
  });
  tearDown(() => db.close());

  test('antre sebelum, antre sekarang, terkirim di antaranya → dilewati; '
      'terkirim sebelum begin → tidak', () async {
    sent.record('users/u1/categories/lama');
    await sisipAntrean(db, 'users/u1/categories/a', SyncOperation.update);
    final g = await guards.begin('users/u1/categories');
    await db.delete(db.syncQueue).go();
    await sisipAntrean(db, 'users/u1/categories/b', SyncOperation.delete);
    sent.record('users/u1/categories/c');
    sent.record('users/u1/categories2/d');
    expect(await g.skip(), {'a', 'b', 'c'});
  });

  test('terkirim selagi begin membaca antrean → tetap dilewati', () async {
    final f = guards.begin('users/u1/categories');
    sent.record('users/u1/categories/a');
    expect(await (await f).skip(), {'a'});
  });

  test('dua tarikan bersamaan tidak saling memengaruhi', () async {
    final satu = await guards.begin('users/u1/categories');
    sent.record('users/u1/categories/a');
    final dua = await guards.begin('users/u1/categories');
    expect(await satu.skip(), {'a'});
    expect(await dua.skip(), isEmpty);
  });
}
