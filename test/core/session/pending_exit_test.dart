import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/core/session/pending_exit.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';

import '../../helpers/penanda_hapus_akun_tiruan.dart';

/// Penanda dari proses sebelumnya: baru terbaca sesudah [load].
class _PenandaDisk extends PenandaHapusAkunTiruan {
  _PenandaDisk(super.urutan);
  AccountDeletion? diDisk;

  @override
  Future<void> load() async => current = diDisk;
}

void main() {
  late AppDatabase db;
  late _PenandaDisk penanda;
  late List<String> urutan;
  late bool signOutBerhasil;
  late Future<void> Function() akhiri;
  String? uid;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    urutan = [];
    penanda = _PenandaDisk(urutan);
    signOutBerhasil = true;
    uid = 'A';
    akhiri = () async => urutan.add('akhiri');
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: 't1',
            collectionPath: 'users/A/transactions/t1',
            data: '{}',
            operation: SyncOperation.create,
            createdAt: DateTime(2026),
          ),
        );
    await db
        .into(db.goals)
        .insert(
          GoalsCompanion.insert(
            title: 'Laptop',
            targetAmount: 100,
            targetDate: DateTime(2027),
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        );
  });
  tearDown(() => db.close());

  Future<void> tulis(String kunci, String nilai) => db
      .into(db.localMeta)
      .insertOnConflictUpdate(
        LocalMetaCompanion.insert(key: kunci, value: nilai),
      );
  Future<void> pemilik(String nilai) => tulis(kLocalMetaOwnerUid, nilai);
  Future<void> barisKeluar(String nilai) =>
      tulis(kLocalMetaSignOutPendingUid, nilai);

  void tandai(DeletionStage tahap) => penanda.diDisk = AccountDeletion(
    uid: 'A',
    stage: tahap,
    requestedAt: DateTime(2026),
  );

  Future<bool> adaBarisKeluar() async => (await db.select(db.localMeta).get())
      .any((m) => m.key == kLocalMetaSignOutPendingUid);
  Future<int> jumlahData() async =>
      (await db.select(db.goals).get()).length +
      (await db.select(db.syncQueue).get()).length;

  Future<void> jalankan() => PendingExit(
    deletionMarker: penanda,
    db: db,
    currentUid: () => uid,
    signOut: () async {
      urutan.add('signOut');
      if (signOutBerhasil) uid = null;
      return signOutBerhasil;
    },
    disableLock: () async => urutan.add('kunci'),
    endLocalSession: () => akhiri(),
    cleanupTimeout: const Duration(milliseconds: 20),
  ).run().timeout(const Duration(seconds: 5));

  test('tanpa penanda → data dan sesi tidak disentuh', () async {
    await pemilik('A');
    await jalankan();
    expect(await jumlahData(), 2);
    expect(urutan, isEmpty);
  });

  test('confirmed A, pemilik A → signOut, data dan antrean kosong, penanda '
      'hilang', () async {
    await pemilik('A');
    tandai(DeletionStage.confirmed);
    await jalankan();
    expect(await jumlahData(), 0);
    expect(urutan, ['signOut', 'kunci', 'akhiri', 'penanda-hapus']);
  });

  test('confirmed A, data sudah kosong tetapi A masih login → signOut, '
      'penanda hilang', () async {
    await db.clearAllLocalData();
    tandai(DeletionStage.confirmed);
    await jalankan();
    expect(uid, isNull);
    expect(penanda.current, isNull);
  });

  test('confirmed A, signOut gagal → penanda tetap', () async {
    await pemilik('A');
    tandai(DeletionStage.confirmed);
    signOutBerhasil = false;
    await jalankan();
    expect(await jumlahData(), 0);
    expect(penanda.isHeld('A'), isTrue);
  });

  test(
    'confirmed A, sapuan gagal → penanda tetap, run tidak melempar',
    () async {
      await pemilik('A');
      tandai(DeletionStage.confirmed);
      await db.customStatement(
        'CREATE TRIGGER tolak BEFORE DELETE ON goals '
        "BEGIN SELECT RAISE(ABORT, 'disk'); END",
      );
      await jalankan();
      expect(await jumlahData(), 2);
      expect(penanda.isHeld('A'), isTrue);
    },
  );

  test('confirmed A, pemilik B → data B utuh, B tidak dikeluarkan, penanda '
      'hilang', () async {
    await pemilik('B');
    uid = 'B';
    tandai(DeletionStage.confirmed);
    await jalankan();
    expect(await jumlahData(), 2);
    expect(uid, 'B');
    expect(urutan, ['penanda-hapus']);
  });

  test(
    'confirmed A, belum ada pemilik, B login → B tidak dikeluarkan',
    () async {
      uid = 'B';
      tandai(DeletionStage.confirmed);
      await jalankan();
      expect(uid, 'B');
      expect(penanda.current, isNull);
    },
  );

  test('pemilik gagal dibaca → tidak menyapu, penanda tetap', () async {
    tandai(DeletionStage.confirmed);
    await db.customStatement('DROP TABLE local_meta');
    await jalankan();
    expect(await jumlahData(), 2);
    expect(penanda.isHeld('A'), isTrue);
    expect(urutan, isEmpty);
  });

  test('requested A, A masih login → data utuh, tidak ada signOut', () async {
    await pemilik('A');
    tandai(DeletionStage.requested);
    await jalankan();
    expect(await jumlahData(), 2);
    expect(urutan, isEmpty);
    expect(penanda.isHeld('A'), isTrue);
  });

  test(
    'requested A, tidak ada yang login → data kosong, penanda hilang',
    () async {
      await pemilik('A');
      uid = null;
      tandai(DeletionStage.requested);
      await jalankan();
      expect(await jumlahData(), 0);
      expect(urutan, ['kunci', 'akhiri', 'penanda-hapus']);
    },
  );

  test('requested A, pemilik B → data B utuh, penanda hilang', () async {
    await pemilik('B');
    uid = 'B';
    tandai(DeletionStage.requested);
    await jalankan();
    expect(await jumlahData(), 2);
    expect(penanda.current, isNull);
  });

  test('baris keluar A, A masih login → signOut, baris hilang', () async {
    await barisKeluar('A');
    await jalankan();
    expect(urutan, ['signOut', 'akhiri']);
    expect(await adaBarisKeluar(), isFalse);
  });

  test('baris keluar A, signOut gagal → baris tetap', () async {
    await barisKeluar('A');
    signOutBerhasil = false;
    await jalankan();
    expect(await adaBarisKeluar(), isTrue);
  });

  test(
    'baris keluar A, tidak ada yang login → sesi diakhiri, baris hilang',
    () async {
      await barisKeluar('A');
      uid = null;
      await jalankan();
      expect(urutan, ['akhiri']);
      expect(await adaBarisKeluar(), isFalse);
    },
  );

  test('baris keluar A, B login → B tidak dikeluarkan, baris hilang', () async {
    await barisKeluar('A');
    uid = 'B';
    await jalankan();
    expect(urutan, isEmpty);
    expect(uid, 'B');
    expect(await adaBarisKeluar(), isFalse);
  });

  test('endLocalSession menggantung → run tetap selesai', () async {
    await pemilik('A');
    tandai(DeletionStage.confirmed);
    akhiri = () => Completer<void>().future;
    await jalankan();
    expect(penanda.current, isNull);
  });

  test('endLocalSession melempar → run tetap selesai', () async {
    await barisKeluar('A');
    akhiri = () => throw StateError('plugin');
    await jalankan();
    expect(await adaBarisKeluar(), isFalse);
  });
}
