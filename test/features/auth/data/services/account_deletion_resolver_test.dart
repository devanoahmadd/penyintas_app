import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/auth/data/datasources/account_deletion_marker_impl.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../helpers/prefs_tiruan.dart';

class _MockRepo extends Mock implements AuthRepository {}

void main() {
  late _MockRepo repo;
  late AccountDeletionMarkerImpl penanda;
  late AccountDeletionResolver penentu;
  late StreamController<String?> uid;
  late StreamController<List<ConnectivityResult>> koneksi;
  late List<String> urutan;
  late List<String> terkirim;
  late DateTime jam;
  String? uidAktif;
  Future<void> Function()? lindungi;

  // Dipanggil lagi di dalam `fakeAsync`: Future dan stream yang lahir di luar
  // zona itu tidak ikut maju bersama waktunya.
  void siapkan() {
    SharedPreferencesAsyncPlatform.instance = PrefsTiruan();
    repo = _MockRepo();
    uid = StreamController.broadcast(sync: true);
    koneksi = StreamController.broadcast(sync: true);
    urutan = [];
    terkirim = [];
    jam = DateTime.utc(2026, 12, 25);
    uidAktif = 'a';
    lindungi = null;
    penanda = AccountDeletionMarkerImpl(
      SharedPreferencesAsync(),
      clock: () => jam,
    );
    penentu = AccountDeletionResolver(
      marker: penanda,
      repository: repo,
      currentUid: () => uidAktif,
      uidChanges: uid.stream,
      connectivityChanges: koneksi.stream,
      protectLocalData: () async {
        urutan.add('lindungi:${penanda.isHeld('a')}');
        await lindungi?.call();
      },
      onReleased: (u) => urutan.add('dilepas:$u:${penanda.isHeld(u)}'),
      clock: () => jam,
    );
    penentu.confirmed.listen(terkirim.add);
  }

  setUp(siapkan);

  void jawab(AccountStatus s) =>
      when(() => repo.accountStatus()).thenAnswer((_) async => s);

  /// Tiruan SDK: jawabannya datang bersama uid yang hilang.
  void jawabDanKeluarkan(AccountStatus s) =>
      when(() => repo.accountStatus()).thenAnswer((_) async {
        uidAktif = null;
        uid.add(null);
        return s;
      });

  Future<void> minta() => penanda.mark('a', DeletionStage.requested);

  /// Waktu uji maju bersama jam yang dibaca penanda dan penentu.
  void maju(FakeAsync async, Duration d) {
    const langkah = Duration(seconds: 1);
    for (var t = Duration.zero; t < d; t += langkah) {
      jam = jam.add(langkah);
      async.elapse(langkah);
    }
  }

  void jalan(void Function(FakeAsync async) isi) => fakeAsync((async) {
    siapkan();
    isi(async);
    penentu.dispose();
    async.flushMicrotasks();
  });

  group('kepastian', () {
    test(
      'user-not-found, uid masih ada → deleted, confirmed terkirim',
      () async {
        await minta();
        jawab(AccountStatus.deleted);
        expect(await penentu.enterWaiting(), AccountStatus.deleted);
        await pumpEventQueue();
        expect(terkirim, ['a']);
        expect(penanda.current!.stage, DeletionStage.confirmed);
        penentu.dispose();
      },
    );

    test('SDK mengeluarkan pengguna sebelum galat tiba → confirmed berisi uid '
        'dari penanda', () async {
      await minta();
      jawabDanKeluarkan(AccountStatus.unknown);
      penentu.start();
      expect(await penentu.check(), AccountStatus.deleted);
      await pumpEventQueue();
      expect(terkirim, ['a']);
      expect(penentu.isWaiting, isFalse);
      penentu.dispose();
    });

    test('SDK mengeluarkan pengguna sesudah galat tiba → confirmed berisi uid '
        'dari penanda, sekali', () async {
      await minta();
      jawab(AccountStatus.deleted);
      penentu.start();
      await penentu.check();
      uidAktif = null;
      uid.add(null);
      await pumpEventQueue();
      expect(terkirim, ['a']);
      penentu.dispose();
    });

    test('uid hilang tanpa check (penyegaran token) → confirmed', () async {
      jawab(AccountStatus.unknown);
      penentu.start();
      await minta();
      uidAktif = null;
      uid.add(null);
      await pumpEventQueue();
      expect(terkirim, ['a']);
      expect(penanda.current!.stage, DeletionStage.confirmed);
      verifyNever(() => repo.accountStatus());
      penentu.dispose();
    });

    test('tanpa penanda, uid hilang → tidak ada apa-apa', () async {
      penentu.start();
      uidAktif = null;
      uid.add(null);
      await pumpEventQueue();
      expect(terkirim, isEmpty);
      expect(penentu.wait, DeletionWait.none);
      penentu.dispose();
    });

    test('start: penanda ada, sudah tidak login → confirmed', () async {
      await minta();
      uidAktif = null;
      penentu.start();
      await pumpEventQueue();
      expect(terkirim, ['a']);
      expect(penentu.isWaiting, isFalse);
      penentu.dispose();
    });

    test(
      'start: akun lain sudah login → confirmed, app tidak ditahan',
      () async {
        await minta();
        uidAktif = 'b';
        penentu.start();
        await pumpEventQueue();
        expect(terkirim, ['a']);
        expect(penentu.isWaiting, isFalse);
        penentu.dispose();
      },
    );

    test('confirmed terkirim juga ke pelanggan yang datang belakangan, '
        'berhenti sesudah penanda dihapus', () async {
      await minta();
      uidAktif = null;
      penentu.start();
      await pumpEventQueue();
      expect(await penentu.confirmed.first, 'a');

      await penanda.clear();
      final telat = <String>[];
      final sub = penentu.confirmed.listen(telat.add);
      await pumpEventQueue();
      expect(telat, isEmpty);
      await sub.cancel();
      penentu.dispose();
    });

    test('terbukti terhapus, uid masih ada → tetap menunggu; uid hilang → '
        'selesai menunggu', () async {
      await minta();
      jawab(AccountStatus.deleted);
      penentu.start();
      await pumpEventQueue();
      expect(penentu.wait, DeletionWait.checking);

      uidAktif = null;
      uid.add(null);
      expect(penentu.isWaiting, isFalse);
      penentu.dispose();
    });

    // AuthBloc menghapus penanda sesudah signOut; kabar "tidak ada user" bisa
    // baru tiba sesudah itu.
    test('penanda sudah dihapus sebelum uid null tiba → tetap selesai '
        'menunggu', () async {
      await minta();
      jawab(AccountStatus.deleted);
      penentu.start();
      await pumpEventQueue();
      await penanda.clear();
      uidAktif = null;
      uid.add(null);
      expect(penentu.isWaiting, isFalse);
      penentu.dispose();
    });
  });

  group('menunggu', () {
    test('start tanpa penanda → tidak menunggu, tidak memeriksa', () {
      penentu.start();
      expect(penentu.isWaiting, isFalse);
      verifyZeroInteractions(repo);
      penentu.dispose();
    });

    test('start dengan penanda → menunggu secara sinkron', () async {
      await minta();
      jawab(AccountStatus.unknown);
      penentu.start();
      expect(penentu.wait, DeletionWait.checking);
      await pumpEventQueue();
      expect(penentu.wait, DeletionWait.unknown);
      penentu.dispose();
    });

    test('exists sebelum 2 menit → unknown; sesudahnya → incomplete', () {
      jalan((async) {
        jawab(AccountStatus.exists);
        minta();
        async.flushMicrotasks();
        penentu.enterWaiting();
        maju(async, const Duration(seconds: 119));
        expect(penentu.wait, DeletionWait.unknown);
        maju(async, const Duration(seconds: 16));
        expect(penentu.wait, DeletionWait.incomplete);
      });
    });

    test('unknown terus → diperiksa lagi tiap 15 detik; berhenti sesudah '
        'dispose', () {
      fakeAsync((async) {
        siapkan();
        jawab(AccountStatus.unknown);
        minta();
        async.flushMicrotasks();
        penentu.enterWaiting();
        async.flushMicrotasks();
        verify(() => repo.accountStatus()).called(1);
        maju(async, const Duration(seconds: 45));
        verify(() => repo.accountStatus()).called(3);
        penentu.dispose();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('pewaktu berhenti begitu terbukti terhapus', () {
      jalan((async) {
        jawab(AccountStatus.deleted);
        minta();
        async.flushMicrotasks();
        penentu.enterWaiting();
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('app kembali ke depan dan koneksi kembali → langsung diperiksa; '
        'event none tidak', () async {
      await minta();
      jawab(AccountStatus.unknown);
      penentu.start();
      await pumpEventQueue();
      verify(() => repo.accountStatus()).called(1);

      penentu.onResumed();
      await pumpEventQueue();
      verify(() => repo.accountStatus()).called(1);

      koneksi.add([ConnectivityResult.none]);
      await pumpEventQueue();
      verifyNever(() => repo.accountStatus());

      koneksi.add([ConnectivityResult.wifi]);
      await pumpEventQueue();
      verify(() => repo.accountStatus()).called(1);
      penentu.dispose();
    });

    test('tidak menunggu → resume dan koneksi tidak memeriksa', () async {
      penentu.start();
      penentu.onResumed();
      koneksi.add([ConnectivityResult.wifi]);
      await pumpEventQueue();
      verifyZeroInteractions(repo);
      penentu.dispose();
    });

    test('pemeriksaan bersamaan digabung', () async {
      await minta();
      final jawaban = Completer<AccountStatus>();
      when(() => repo.accountStatus()).thenAnswer((_) => jawaban.future);
      final dua = Future.wait([penentu.check(), penentu.check()]);
      jawaban.complete(AccountStatus.unknown);
      await dua;
      verify(() => repo.accountStatus()).called(1);
      penentu.dispose();
    });

    test(
      'pemeriksaan otomatis tidak menampilkan checking; tombol iya',
      () async {
        await minta();
        jawab(AccountStatus.unknown);
        penentu.start();
        await pumpEventQueue();
        final tampil = <DeletionWait>[];
        penentu.addListener(() => tampil.add(penentu.wait));

        penentu.onResumed();
        await pumpEventQueue();
        expect(tampil, isEmpty);

        await penentu.check();
        expect(tampil, [DeletionWait.checking, DeletionWait.unknown]);
        penentu.dispose();
      },
    );

    test('incomplete, lalu akun terhapus → confirmed', () {
      jalan((async) {
        jawab(AccountStatus.exists);
        minta();
        async.flushMicrotasks();
        jam = jam.add(const Duration(minutes: 3));
        penentu.enterWaiting();
        async.flushMicrotasks();
        expect(penentu.wait, DeletionWait.incomplete);

        jawab(AccountStatus.deleted);
        maju(async, const Duration(seconds: 15));
        expect(terkirim, ['a']);
        expect(penentu.wait, DeletionWait.checking);
      });
    });

    test('jam mundur → hitungan diulang, tidak macet selamanya', () {
      jalan((async) {
        jawab(AccountStatus.exists);
        minta();
        async.flushMicrotasks();
        jam = jam.subtract(const Duration(days: 30));
        penentu.enterWaiting();
        async.flushMicrotasks();
        expect(penentu.wait, DeletionWait.unknown);
        maju(async, const Duration(seconds: 135));
        expect(penentu.wait, DeletionWait.incomplete);
      });
    });

    test('reload menggantung → check selesai unknown', () {
      jalan((async) {
        when(
          () => repo.accountStatus(),
        ).thenAnswer((_) => Completer<AccountStatus>().future);
        minta();
        async.flushMicrotasks();
        AccountStatus? hasil;
        penentu.check().then((s) => hasil = s);
        async.elapse(const Duration(seconds: 10));
        expect(hasil, AccountStatus.unknown);
      });
    });

    test('repository melempar → unknown, tidak melempar', () async {
      await minta();
      when(() => repo.accountStatus()).thenThrow(StateError('x'));
      expect(await penentu.check(), AccountStatus.unknown);
      penentu.dispose();
    });
  });

  group('release', () {
    Future<void> sampaiIncomplete() async {
      await minta();
      jam = jam.add(const Duration(minutes: 3));
      jawab(AccountStatus.exists);
      await penentu.enterWaiting();
      expect(penentu.wait, DeletionWait.incomplete);
    }

    test('saat unknown → ditolak', () async {
      await minta();
      jawab(AccountStatus.unknown);
      await penentu.enterWaiting();
      expect(await penentu.release(), isFalse);
      expect(penanda.isHeld('a'), isTrue);
      expect(urutan, isEmpty);
      penentu.dispose();
    });

    test('saat incomplete → data dilindungi, penanda hilang, pendengar '
        'diberi tahu, onReleased sekali', () async {
      await sampaiIncomplete();
      penentu.addListener(
        () => urutan.add('kabar:${penentu.wait.name}:${penanda.isHeld('a')}'),
      );
      expect(await penentu.release(), isTrue);
      expect(urutan, ['lindungi:true', 'kabar:none:false', 'dilepas:a:false']);
      expect(penentu.isWaiting, isFalse);
      penentu.dispose();
    });

    test('protectLocalData gagal → false, penanda tetap, tetap incomplete, '
        'onReleased tidak dipanggil', () async {
      await sampaiIncomplete();
      lindungi = () async => throw StateError('disk');
      expect(await penentu.release(), isFalse);
      expect(penanda.isHeld('a'), isTrue);
      expect(penentu.wait, DeletionWait.incomplete);
      expect(urutan, ['lindungi:true']);
      penentu.dispose();
    });

    test(
      'akun terbukti terhapus selagi data dilindungi → tidak dilepas',
      () async {
        await sampaiIncomplete();
        lindungi = () async {
          jawab(AccountStatus.deleted);
          penentu.onResumed();
          await pumpEventQueue();
        };
        expect(await penentu.release(), isFalse);
        expect(penanda.isHeld('a'), isTrue);
        expect(terkirim, ['a']);
        penentu.dispose();
      },
    );

    test('dua ketukan bersamaan → onReleased sekali', () async {
      await sampaiIncomplete();
      await Future.wait([penentu.release(), penentu.release()]);
      expect(urutan.where((u) => u.startsWith('dilepas')), hasLength(1));
      penentu.dispose();
    });
  });
}
