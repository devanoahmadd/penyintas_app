import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/streak/data/models/streak_mark_model.dart';
import 'package:penyintas_app/features/streak/domain/entities/streak_meta_values.dart';

/// Keadaan lokal SEBELUM server dibaca. Jawaban server hanya boleh mengubah
/// baris yang tidak bergerak sejak potret ini.
class StreakPullSnapshot {
  const StreakPullSnapshot({required this.rows, required this.pending});

  /// Semua baris lokal, kunci `dayKey`.
  final Map<int, StreakDayMark> rows;

  /// `dayKey` (sebagai id dokumen) yang masih punya item antrean.
  final Set<String> pending;
}

abstract class StreakLocalDatasource {
  Stream<Set<int>> watchMarkedDays();

  /// Penanda MENTAH, termasuk baris `viaClockCorrection` (D-11/D-17).
  /// HANYA untuk pertanyaan "sudah pernah ditekan?".
  Stream<Set<int>> watchAllMarkDays();

  Future<Set<int>> readMarkedDays();
  Stream<Set<int>> watchTransactionDays({required int epochDay});
  Future<Set<int>> readTransactionDays({required int epochDay});
  Future<StreakMetaValues> readMeta();
  Future<void> saveMeta(StreakMetaValues meta);

  /// TIDAK PERNAH menimpa baris yang sudah ada (D-4).
  ///
  /// [buangAntrean]: path dokumen hari itu. Item lamanya (mis. delete dari
  /// pembatalan sebelumnya) dibuang dalam transaksi yang sama, supaya tidak
  /// ikut membuang delete dari pembatalan yang datang sesudah baris ini.
  /// [ensureCurrent]: sesi yang sudah berganti membatalkan semuanya.
  Future<void> insertMark({
    required int dayKey,
    required DateTime markedAt,
    required String timezone,
    required bool viaClockCorrection,
    String? buangAntrean,
    void Function()? ensureCurrent,
  });

  /// Baris apa adanya — dipakai `markToday()`/`unmarkToday()` untuk memutuskan
  /// (D-4, D-5, D-8). `null` berarti hari itu memang belum pernah ditandai.
  Future<StreakDayMark?> findMark(int dayKey);
  Future<bool> hasMark(int dayKey);

  /// Baris yang belum pernah sampai ke Firestore DAN layak dikirim (D-6).
  /// Diurutkan `dayKey` MENAIK: yang paling lama tertahan harus lolos batas
  /// `kMaxPushPerSession` lebih dulu (D-18).
  Future<List<StreakDayMark>> readUnsyncedMarks();

  Future<void> deleteMark(int dayKey);

  /// Batalkan hari itu: hapus baris, buang antrean [path], antrekan delete —
  /// satu transaksi.
  Future<void> unmarkAndQueueDelete({
    required int dayKey,
    required String path,
    required void Function() ensureCurrent,
  });

  /// Antrekan `create` dari baris yang tersimpan. `false` bila barisnya sudah
  /// tiada atau [markedAt]-nya berbeda: hari itu dibatalkan (mungkin ditandai
  /// ulang) selagi kiriman langsungnya menunggu.
  Future<bool> queueMark({
    required int dayKey,
    required DateTime markedAt,
    required String path,
    required void Function() ensureCurrent,
  });

  /// Tandai terkirim HANYA bila isinya masih yang dikirim ([markedAt], per
  /// detik). Mengembalikan jumlah baris yang kena; bila satu, `create` lama
  /// untuk path [buangCreate] ikut dibuang dalam transaksi yang sama.
  Future<int> markSynced(
    int dayKey, {
    required DateTime markedAt,
    String? buangCreate,
  });

  /// Semua baris kembali "belum terkirim", supaya [applyRemoteMarks] tidak
  /// membuangnya saat cloud sudah kosong karena hapus akun yang setengah jadi.
  Future<void> markAllUnsynced();

  /// Buang item `SyncQueue` tertunda untuk [collectionPath] yang sama persis.
  /// Mengembalikan jumlah item ber-operasi `create` yang dibuang.
  ///
  /// [hanyaOperasi] (TEMUAN R3) — kalau diisi, HANYA item dengan operasi itu
  /// yang disaring & dibuang; item lain untuk path yang sama TIDAK
  /// tersentuh. `null` (default) membuang semua operasi untuk path itu;
  /// hanya aman bila penggantinya ditulis dalam transaksi yang sama. Tanpa
  /// pengganti ([markSynced]) WAJIB memakai filter, supaya `delete` sah dari
  /// `unmarkToday()` tidak ikut termakan.
  Future<int> purgePendingSyncFor(
    String collectionPath, {
    SyncOperation? hanyaOperasi,
  });

  Future<void> addToSyncQueue({
    required String itemId,
    required String collectionPath,
    required Map<String, dynamic> data,
    required SyncOperation operation,
  });

  /// Potret untuk [applyRemoteMarks], dibaca dalam satu transaksi.
  Future<StreakPullSnapshot> snapshotForPull(String uid);

  /// Terapkan hasil tarikan dalam SATU transaksi:
  ///
  /// 1. Insert bila belum ada, JANGAN timpa baris lokal. Baris lokal bisa
  ///    memegang `viaClockCorrection`; menimpanya akan mencuci tanda itu —
  ///    persis kelas kesalahan yang aturan "tak pernah disinkronkan" dibuat
  ///    untuk mencegah.
  ///    Hari yang masih antre, atau dibatalkan sejak [before], dilewati.
  /// 2. Hapus baris lokal yang SUDAH tersinkron sejak [before] namun TIDAK ADA
  ///    lagi di hasil tarikan (D-14). Remote berwenang untuk baris yang PERNAH naik; baris
  ///    `isSynced == false` (belum sempat naik) TIDAK PERNAH disentuh.
  /// 3. [ensureCurrent]: sesi yang sudah berganti membatalkan keduanya.
  Future<void> applyRemoteMarks(
    List<StreakMarkModel> models, {
    required String uid,
    required StreakPullSnapshot before,
    required int sinceDayKey,
    required void Function() ensureCurrent,
  });
}

class StreakLocalDatasourceImpl implements StreakLocalDatasource {
  StreakLocalDatasourceImpl(this._db);

  final AppDatabase _db;

  /// Paralel hook B2 (lihat [readTransactionDays]): baris via-koreksi-jam
  /// dibuang DI SINI, bukan di kalkulator, supaya `computeStreak()` tetap
  /// murni & bisa diuji tanpa database.
  SimpleSelectStatement<$StreakDayMarksTable, StreakDayMark> _bersih() =>
      _db.select(_db.streakDayMarks)
        ..where((t) => t.viaClockCorrection.equals(false));

  @override
  Stream<Set<int>> watchMarkedDays() =>
      _bersih().watch().map((rows) => rows.map((r) => r.dayKey).toSet());

  /// MENTAH — tanpa filter `viaClockCorrection` (D-11/D-17). Ia menjawab
  /// "sudah pernah ditekan?", bukan "menghitung?". Dipakai HANYA oleh aturan
  /// CTA; replay dan `cellFor` tetap memakai [watchMarkedDays].
  @override
  Stream<Set<int>> watchAllMarkDays() => _db
      .select(_db.streakDayMarks)
      .watch()
      .map((rows) => rows.map((r) => r.dayKey).toSet());

  @override
  Future<Set<int>> readMarkedDays() async =>
      (await _bersih().get()).map((r) => r.dayKey).toSet();

  /// Proyeksi sempit lewat query builder Drift, pengelompokan di Dart.
  ///
  /// TIDAK memakai `GROUP BY` SQL: Drift menyimpan DateTime sebagai INTEGER
  /// unix-detik UTC, sehingga mengelompokkan per hari LOKAL menuntut
  /// `date(date,'unixepoch','localtime')` — sebuah `customStatement`, yang
  /// pola Drift proyek ini larang untuk query standar. Lagipula aturan hari
  /// aman butuh DUA kolom sekaligus (`date` dan `createdAt` dalam jendela
  /// D..D+2) — itu predikat dua-dimensi, bukan agregasi satu kolom.
  ///
  /// Filternya tetap di SQL agar index `idx_transactions_date` terpakai, dan
  /// yang ditarik HANYA dua kolom (`selectOnly` + `addColumns`) — bukan baris
  /// penuh. Ini bukan gaya: query ini berjalan ulang di setiap perubahan tabel
  /// transaksi, dan pada akun tiga tahun (~11 ribu baris) menarik seluruh
  /// kolom berarti memateri ulang seluruh tabel paling ramai di app, di HP
  /// kelas bawah, hanya untuk membaca dua tanggal.
  JoinedSelectStatement<$TransactionsTable, Transaction> _txSejak(
    int epochDay,
  ) => _db.selectOnly(_db.transactions)
    ..addColumns([_db.transactions.date, _db.transactions.createdAt])
    ..where(
      _db.transactions.date.isBiggerOrEqualValue(localMidnightOf(epochDay)),
    );

  Set<int> _keHariAman(List<TypedResult> rows) {
    final days = <int>{};
    for (final r in rows) {
      // hook B2: transaksi buatan sistem dilewati di sini saat B2 Transaksi
      // Berulang dibangun — streak mencerminkan kehadiran user, bukan cron.
      final d = localDayKey(r.read(_db.transactions.date)!);
      final c = localDayKey(r.read(_db.transactions.createdAt)!);
      // Batas bawah menutup celah menabung streak di muka; batas atas adalah
      // jendela penyusulan 2 hari (K5).
      if (c >= d && c <= addDays(d, 2)) days.add(d);
    }
    return days;
  }

  @override
  Stream<Set<int>> watchTransactionDays({required int epochDay}) =>
      _txSejak(epochDay).watch().map(_keHariAman);

  @override
  Future<Set<int>> readTransactionDays({required int epochDay}) async =>
      _keHariAman(await _txSejak(epochDay).get());

  @override
  Future<StreakMetaValues> readMeta() async {
    final row = await (_db.select(
      _db.streakMeta,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    // Baris hilang bukan galat: clearAllLocalData() menyapunya saat logout
    // dan HANYA membuat ulang baris preferences.
    if (row == null) return StreakMetaValues.empty;
    return StreakMetaValues(
      lastSeenDay: row.lastSeenDay,
      maxSeenDay: row.maxSeenDay,
      lastCelebratedRuas: row.lastCelebratedRuas,
      clockAnomalyCount: row.clockAnomalyCount,
      acknowledgedBreakDay: row.acknowledgedBreakDay,
    );
  }

  @override
  Future<void> saveMeta(StreakMetaValues meta) => _db
      .into(_db.streakMeta)
      .insertOnConflictUpdate(
        StreakMetaCompanion.insert(
          id: const Value(1),
          lastSeenDay: Value(meta.lastSeenDay),
          maxSeenDay: Value(meta.maxSeenDay),
          lastCelebratedRuas: Value(meta.lastCelebratedRuas),
          clockAnomalyCount: Value(meta.clockAnomalyCount),
          acknowledgedBreakDay: Value(meta.acknowledgedBreakDay),
        ),
      );

  /// `insertOrIgnore`, BUKAN `insertOnConflictUpdate` (D-4). Baris yang sudah
  /// ada tidak boleh tersentuh: kalau jam device mundur ke hari yang KEBETULAN
  /// sudah pernah ditandai jujur, menimpanya akan menurunkan penanda itu jadi
  /// `viaClockCorrection` dan memutus ruas user yang tidak curang apa pun —
  /// sekaligus membuat lokal berselisih dengan dokumen remote yang tetap
  /// bersih. Mustahil secara konstruksi lebih baik daripada dijaga sebuah `if`.
  ///
  /// `dayKey` WAJIB dibungkus `Value(...)` di sini. Drift memperlakukan
  /// `dayKey` sebagai alias `rowid` SQLite (satu-satunya `IntColumn` primary
  /// key tanpa default eksplisit), sehingga generator membuatnya OPSIONAL
  /// (`Value<int>` berdefault `Value.absent()`) di `Companion.insert` —
  /// BUKAN `int` wajib. Melupakan baris ini tetap mengompilasi dan diam-diam
  /// menghasilkan rowid auto-increment (1, 2, 3, …), bukan `yyyymmdd`. Lihat
  /// test "T31" dan test watchMarkedDays yang membuktikan round-trip
  /// `dayKey`.
  @override
  Future<void> insertMark({
    required int dayKey,
    required DateTime markedAt,
    required String timezone,
    required bool viaClockCorrection,
    String? buangAntrean,
    void Function()? ensureCurrent,
  }) => _db.transaction(() async {
    if (buangAntrean != null) await purgePendingSyncFor(buangAntrean);
    await _db
        .into(_db.streakDayMarks)
        .insert(
          StreakDayMarksCompanion.insert(
            dayKey: Value(dayKey),
            markedAt: markedAt,
            timezone: timezone,
            viaClockCorrection: Value(viaClockCorrection),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    ensureCurrent?.call();
  });

  @override
  Future<StreakDayMark?> findMark(int dayKey) => (_db.select(
    _db.streakDayMarks,
  )..where((t) => t.dayKey.equals(dayKey))).getSingleOrNull();

  @override
  Future<bool> hasMark(int dayKey) async => await findMark(dayKey) != null;

  /// Baris via-koreksi-jam sengaja TIDAK PERNAH ikut — ia tak boleh naik ke
  /// Firestore dalam keadaan apa pun (spec §4.7).
  @override
  Future<List<StreakDayMark>> readUnsyncedMarks() =>
      (_db.select(_db.streakDayMarks)
            ..where(
              (t) =>
                  t.isSynced.equals(false) & t.viaClockCorrection.equals(false),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.dayKey)]))
          .get();

  @override
  Future<void> deleteMark(int dayKey) => (_db.delete(
    _db.streakDayMarks,
  )..where((t) => t.dayKey.equals(dayKey))).go();

  @override
  Future<void> unmarkAndQueueDelete({
    required int dayKey,
    required String path,
    required void Function() ensureCurrent,
  }) => _db.transaction(() async {
    await deleteMark(dayKey);
    await purgePendingSyncFor(path);
    await addToSyncQueue(
      itemId: '$dayKey',
      collectionPath: path,
      data: const {},
      operation: SyncOperation.delete,
    );
    ensureCurrent();
  });

  @override
  Future<bool> queueMark({
    required int dayKey,
    required DateTime markedAt,
    required String path,
    required void Function() ensureCurrent,
  }) => _db.transaction(() async {
    final row =
        await (_db.select(_db.streakDayMarks)..where(
              (t) => t.dayKey.equals(dayKey) & t.markedAt.equals(markedAt),
            ))
            .getSingleOrNull();
    if (row != null) {
      await purgePendingSyncFor(path);
      await addToSyncQueue(
        itemId: '$dayKey',
        collectionPath: path,
        data: StreakMarkModel(
          dayKey: row.dayKey,
          markedAt: row.markedAt,
          timezone: row.timezone,
        ).toFirestore(updatedAtMs: DateTime.now().millisecondsSinceEpoch),
        operation: SyncOperation.create,
      );
    }
    ensureCurrent();
    return row != null;
  });

  @override
  Future<int> markSynced(
    int dayKey, {
    required DateTime markedAt,
    String? buangCreate,
  }) => _db.transaction(() async {
    final n =
        await (_db.update(_db.streakDayMarks)..where(
              (t) => t.dayKey.equals(dayKey) & t.markedAt.equals(markedAt),
            ))
            .write(const StreakDayMarksCompanion(isSynced: Value(true)));
    if (n > 0 && buangCreate != null) {
      await purgePendingSyncFor(
        buangCreate,
        hanyaOperasi: SyncOperation.create,
      );
    }
    return n;
  });

  @override
  Future<void> markAllUnsynced() => _db
      .update(_db.streakDayMarks)
      .write(const StreakDayMarksCompanion(isSynced: Value(false)));

  @override
  Future<int> purgePendingSyncFor(
    String collectionPath, {
    SyncOperation? hanyaOperasi,
  }) async {
    // TEMUAN R3 — predikat SELALU menyertakan collectionPath; `hanyaOperasi`
    // MEMPERSEMPIT (bukan menggantikan) predikat itu. Predikat yang sama
    // dipakai untuk select (hitung create yang kena) dan delete (buang
    // fisik), supaya keduanya selalu sepakat baris mana yang tersentuh.
    Expression<bool> predikat($SyncQueueTable t) {
      final samaPath = t.collectionPath.equals(collectionPath);
      return hanyaOperasi == null
          ? samaPath
          : samaPath & t.operation.equalsValue(hanyaOperasi);
    }

    final tertunda = await (_db.select(_db.syncQueue)..where(predikat)).get();
    if (tertunda.isEmpty) return 0;
    await (_db.delete(_db.syncQueue)..where(predikat)).go();
    return tertunda.where((e) => e.operation == SyncOperation.create).length;
  }

  @override
  Future<void> addToSyncQueue({
    required String itemId,
    required String collectionPath,
    required Map<String, dynamic> data,
    required SyncOperation operation,
  }) => _db
      .into(_db.syncQueue)
      .insert(
        SyncQueueCompanion(
          itemId: Value(itemId),
          collectionPath: Value(collectionPath),
          data: Value(jsonEncode(data)),
          operation: Value(operation),
          createdAt: Value(DateTime.now()),
        ),
      );

  static String _koleksi(String uid) => 'users/$uid/streak_marks';

  @override
  Future<StreakPullSnapshot> snapshotForPull(String uid) =>
      _db.transaction(() async {
        final rows = await _db.select(_db.streakDayMarks).get();
        return StreakPullSnapshot(
          rows: {for (final r in rows) r.dayKey: r},
          pending: await pendingDocIds(_db, _koleksi(uid)),
        );
      });

  @override
  Future<void> applyRemoteMarks(
    List<StreakMarkModel> models, {
    required String uid,
    required StreakPullSnapshot before,
    required int sinceDayKey,
    required void Function() ensureCurrent,
  }) => _db.transaction(() async {
    final antre = {
      ...before.pending,
      ...await pendingDocIds(_db, _koleksi(uid)),
    };
    final kini = {
      for (final r in await _db.select(_db.streakDayMarks).get()) r.dayKey,
    };
    await _insertMarks([
      for (final m in models)
        if (!antre.contains(m.docId) &&
            // Ada di potret tetapi kini hilang = dibatalkan selagi server
            // menjawab; jawabannya belum tahu.
            (kini.contains(m.dayKey) || !before.rows.containsKey(m.dayKey)))
          m,
    ]);
    await _deleteSyncedMarksAbsentFrom(
      models.map((m) => m.dayKey).toSet(),
      before: before,
      antre: antre,
      sinceDayKey: sinceDayKey,
    );
    ensureCurrent();
  });

  /// D-14. Kandidatnya disaring dua kali: `isSynced` (hanya baris yang
  /// PERNAH naik) dan `viaClockCorrection` (baris itu tak pernah punya
  /// dokumen remote sama sekali — absennya dari tarikan tidak berarti apa
  /// pun, jadi tak boleh jadi alasan penghapusan).
  ///
  /// Lalu disaring terhadap potret [before]: hanya baris yang SUDAH terkirim
  /// sebelum server dibaca dan tidak berubah sejak itu. Tanda yang baru naik
  /// selagi server menjawab belum tentu termuat di jawabannya.
  Future<void> _deleteSyncedMarksAbsentFrom(
    Set<int> survivingDayKeys, {
    required StreakPullSnapshot before,
    required Set<String> antre,
    required int sinceDayKey,
  }) async {
    final kandidat =
        await (_db.select(_db.streakDayMarks)..where(
              (t) =>
                  t.isSynced.equals(true) &
                  t.viaClockCorrection.equals(false) &
                  t.dayKey.isBiggerOrEqualValue(sinceDayKey),
            ))
            .get();
    final dibuang = kandidat
        .where((r) {
          final dulu = before.rows[r.dayKey];
          return !survivingDayKeys.contains(r.dayKey) &&
              !antre.contains('${r.dayKey}') &&
              dulu != null &&
              dulu.isSynced &&
              dulu.markedAt == r.markedAt;
        })
        .map((r) => r.dayKey)
        .toList();
    if (dibuang.isEmpty) return;
    await (_db.delete(
      _db.streakDayMarks,
    )..where((t) => t.dayKey.isIn(dibuang))).go();
  }

  /// `insertOrIgnore`, sama seperti [insertMark] (D-4 versi tarik). Baris
  /// lokal yang sudah ada — jujur maupun `viaClockCorrection` — tidak boleh
  /// tersentuh: dokumen remote tidak pernah membawa `viaClockCorrection`
  /// sama sekali, jadi menimpa akan mencuci tanda itu tanpa jejak.
  Future<void> _insertMarks(List<StreakMarkModel> models) async {
    for (final m in models) {
      await _db
          .into(_db.streakDayMarks)
          .insert(
            StreakDayMarksCompanion.insert(
              // WAJIB Value(...): dayKey adalah alias rowid (PK tanpa
              // default), generator membuatnya opsional di Companion.insert.
              dayKey: Value(m.dayKey),
              markedAt: m.markedAt,
              timezone: m.timezone,
              isSynced: const Value(true),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }
}
