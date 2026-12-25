import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/session_guard.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  late AppDatabase db;
  late _Auth auth;
  late int akhirSesi;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = _Auth();
    akhirSesi = 0;
  });
  tearDown(() => db.close());

  void login(String? uid) {
    if (uid == null) {
      when(() => auth.currentUser).thenReturn(null);
      return;
    }
    final u = _User();
    when(() => u.uid).thenReturn(uid);
    when(() => auth.currentUser).thenReturn(u);
  }

  DataOwnerGuard guard() => DataOwnerGuard(
    db: db,
    auth: auth,
    onForeignDataCleared: () async => akhirSesi++,
  );

  Future<String?> pemilik() async => (await (db.select(
    db.localMeta,
  )..where((m) => m.key.equals(kLocalMetaOwnerUid))).getSingleOrNull())?.value;

  Future<void> isiDataAkun() async {
    await db
        .into(db.splits)
        .insert(
          SplitsCompanion.insert(
            id: 's1',
            title: 'Warung',
            dayKey: 20260924,
            mode: 'equal',
            total: 90000,
            myShare: 30000,
            paidByMe: true,
            payload: '{}',
            createdAt: DateTime(2026, 9, 24),
            updatedAt: DateTime(2026, 9, 24),
          ),
        );
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: 's1',
            collectionPath: 'users/uA/splits/s1',
            data: '{}',
            operation: SyncOperation.create,
            createdAt: DateTime(2026, 9, 24),
          ),
        );
  }

  test('T14A.1 · belum login → tak melakukan apa pun', () async {
    login(null);
    await guard().bindCurrentUser();
    expect(await pemilik(), isNull);
  });

  test(
    'T14A.2 · pemilik kosong → DIADOPSI tanpa sapuan (instalasi lama naik ke v17)',
    () async {
      await isiDataAkun();
      login('uA');
      await guard().bindCurrentUser();
      expect(await pemilik(), 'uA');
      expect(await db.select(db.splits).get(), hasLength(1));
      expect(akhirSesi, 0);
    },
  );

  test(
    'T14A.3 · pemilik SAMA (sign-out paksa lalu akun yang sama login lagi) → antrean tertunda SELAMAT',
    () async {
      await isiDataAkun();
      login('uA');
      await guard().bindCurrentUser();
      final epoch = db.sessionEpoch;
      await guard().bindCurrentUser();
      expect(await db.select(db.syncQueue).get(), hasLength(1));
      expect(db.sessionEpoch, epoch);
      expect(akhirSesi, 0);
    },
  );

  test(
    'T14A.4 · pemilik BERBEDA → split, antrean, watermark tersapu; epoch naik; akhir sesi lokal; pemilik baru',
    () async {
      await isiDataAkun();
      login('uA');
      await guard().bindCurrentUser();
      await db
          .into(db.localMeta)
          .insert(
            LocalMetaCompanion.insert(
              key: kLocalMetaSplitRestoreMark,
              value: '42',
            ),
          );
      final epoch = db.sessionEpoch;
      login(
        'uB',
      ); // sign-out paksa uA tak menyapu apa pun; uB login di HP yang sama
      await guard().bindCurrentUser();
      expect(await db.select(db.splits).get(), isEmpty);
      expect(await db.select(db.syncQueue).get(), isEmpty);
      expect(await pemilik(), 'uB');
      expect((await db.select(db.localMeta).get()).map((m) => m.key), [
        kLocalMetaOwnerUid,
      ]);
      expect(db.sessionEpoch, epoch + 1);
      expect(akhirSesi, 1);
      expect(SessionGuard(db: db, auth: auth).capture(), isNotNull);
    },
  );

  test(
    'T14A.5 · logout biasa menyapu pemilik → akun lain berikutnya diadopsi tanpa akhir sesi ganda',
    () async {
      login('uA');
      await guard().bindCurrentUser();
      await db.clearAllLocalData(); // jalur SignOutRequested
      login('uB');
      final sesi = SessionGuard(db: db, auth: auth);
      expect(sesi.capture(), isNull);
      await guard().bindCurrentUser();
      expect(sesi.capture(), isNotNull);
      expect(await pemilik(), 'uB');
      expect(akhirSesi, 0);
    },
  );

  Future<void> gagalkan(String aksi, String tabel) => db.customStatement(
    'CREATE TRIGGER gagal BEFORE $aksi ON $tabel '
    "BEGIN SELECT RAISE(ABORT, 'gagal'); END",
  );

  group('segel sesi', () {
    test(
      'T14A.11 · belum login sesudah sapuan → segel TETAP tertutup',
      () async {
        await db.clearAllLocalData();
        login(null);
        await guard().bindCurrentUser();
        expect(db.sessionSealed, isTrue);
      },
    );

    test(
      'T14A.12 · sapuan gagal saat ganti pemilik → galat merambat, segel tertutup, data & pemilik utuh',
      () async {
        await isiDataAkun();
        login('uA');
        await guard().bindCurrentUser();
        await gagalkan('DELETE', 'splits');
        login('uB');
        await expectLater(guard().bindCurrentUser(), throwsA(isA<Exception>()));
        expect(db.sessionSealed, isTrue);
        expect(SessionGuard(db: db, auth: auth).capture(), isNull);
        expect(await pemilik(), 'uA');
        expect(await db.select(db.splits).get(), hasLength(1));
        expect(akhirSesi, 0);
      },
    );

    test(
      'T14A.13 · pemilik SAMA membuka segel: sapuan gagal, lalu pemilik asli kembali',
      () async {
        await isiDataAkun();
        login('uA');
        await guard().bindCurrentUser();
        await gagalkan('DELETE', 'splits');
        login('uB');
        await expectLater(guard().bindCurrentUser(), throwsA(isA<Exception>()));
        expect(db.sessionSealed, isTrue);
        login('uA');
        await guard().bindCurrentUser();
        expect(db.sessionSealed, isFalse);
        expect(await db.select(db.syncQueue).get(), hasLength(1));
      },
    );

    test(
      'T14A.14 · tulis pemilik gagal pada adopsi → galat merambat, segel tertutup',
      () async {
        await db.clearAllLocalData();
        await gagalkan('INSERT', 'local_meta');
        login('uA');
        await expectLater(guard().bindCurrentUser(), throwsA(isA<Exception>()));
        expect(db.sessionSealed, isTrue);
      },
    );

    test(
      'T14A.15 · tulis pemilik gagal pada ganti pemilik → galat merambat, segel tertutup',
      () async {
        login('uA');
        await guard().bindCurrentUser();
        await gagalkan('INSERT', 'local_meta');
        login('uB');
        await expectLater(guard().bindCurrentUser(), throwsA(isA<Exception>()));
        expect(db.sessionSealed, isTrue);
        expect(akhirSesi, 1);
      },
    );

    test(
      'T14A.16 · akhir sesi lokal gagal → tak menggagalkan: pemilik baru tertulis, segel terbuka',
      () async {
        login('uA');
        await guard().bindCurrentUser();
        login('uB');
        await DataOwnerGuard(
          db: db,
          auth: auth,
          onForeignDataCleared: () async => throw StateError('notif gagal'),
        ).bindCurrentUser();
        expect(await pemilik(), 'uB');
        expect(db.sessionSealed, isFalse);
      },
    );
  });

  // Tanpa ini, pengguna yang login ulang dikeluarkan lagi saat app dibuka
  // berikutnya.
  test('ikat pemilik baru → baris keluar terhapus', () async {
    await db.clearAllLocalData(signingOutUid: 'uA');
    login('uA');
    await guard().bindCurrentUser();
    expect((await db.select(db.localMeta).get()).map((m) => m.key), [
      kLocalMetaOwnerUid,
    ]);
  });

  test(
    'baris keluar gagal dihapus → pemilik baru juga tidak tertulis',
    () async {
      await db.clearAllLocalData(signingOutUid: 'uA');
      await db.customStatement(
        'CREATE TRIGGER gagal BEFORE DELETE ON local_meta '
        "BEGIN SELECT RAISE(ABORT, 'gagal'); END",
      );
      login('uA');
      await expectLater(guard().bindCurrentUser(), throwsA(anything));
      expect(await pemilik(), isNull);
      expect(db.sessionSealed, isTrue);
    },
  );
}
