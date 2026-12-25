import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/session/start_session.dart';

void main() {
  late List<String> urutan;
  setUp(() => urutan = []);

  Future<void> mulai(Future<void> Function() selesaikan) => startSession(
    finishPendingExit: selesaikan,
    startSync: () => urutan.add('sync'),
    startTokenRelease: () => urutan.add('token'),
    startDeletionCheck: () => urutan.add('hapus-akun'),
  );

  test('startSession: urutan panggilan', () async {
    await mulai(() async => urutan.add('keluar'));
    expect(urutan, ['keluar', 'sync', 'token', 'hapus-akun']);
  });

  test('startSession: sync tidak mulai sebelum finishPendingExit '
      'selesai', () async {
    final tahan = Completer<void>();
    final selesai = mulai(() => tahan.future);
    await pumpEventQueue();
    expect(urutan, isEmpty);
    tahan.complete();
    await selesai;
    expect(urutan, ['sync', 'token', 'hapus-akun']);
  });

  // Tanpa ini, urutan di atas benar tetapi tidak dipakai siapa pun.
  test('main.dart menjalankan startSession sebelum runApp, tanpa menyalakan '
      'layanan sendiri', () {
    final main = File('lib/main.dart').readAsStringSync();
    final mulai = main.indexOf('await startSession(');
    expect(mulai, greaterThan(main.indexOf('await di.init(')));
    expect(mulai, lessThan(main.indexOf('runApp(const PenyintasApp())')));
    for (final b in [
      'finishPendingExit: di.sl<PendingExit>().run',
      'startSync: di.sl<SyncService>().start',
      'startTokenRelease: di.sl<PendingTokenRelease>().start',
      'startDeletionCheck: di.sl<AccountDeletionResolver>().start',
    ]) {
      expect(main, contains(b));
    }
    expect(main, isNot(contains('.start()')));
  });
}
