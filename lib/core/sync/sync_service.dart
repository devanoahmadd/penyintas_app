import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/sync/sync_paths.dart';

/// Akibat satu kiriman yang gagal.
enum _Nasib {
  /// Jaringan atau servernya yang bermasalah: item lain akan bernasib sama.
  hentikan,

  /// Dokumen ini yang bermasalah: path lain tetap jalan.
  tahanPath,

  /// Tidak akan pernah bisa dikirim.
  buang,
}

/// Satu kiriman yang sedang dipegang Firestore.
class _Kiriman {
  late final Future<void> selesai;

  /// `false` sesudah batas waktunya habis: hasilnya nanti datang terlambat.
  bool ditunggu = true;
}

class SyncService {
  SyncService({
    required AppDatabase db,
    required NetworkInfo networkInfo,
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    // Injectable untuk testing — default ke SyncDispatcher.dispatch
    Future<void> Function(SyncQueueData, FirebaseFirestore)? dispatchFn,
    // P16 — injectable untuk menghitung pencatatan (K2c); default Crashlytics.
    void Function(Object error, StackTrace stack)? recordError,
    // V16 — batas waktu per dispatch; test memendekkannya.
    Duration dispatchTimeout = const Duration(seconds: 30),
    // Akun yang menunggu kepastian hapus akun: antreannya tidak dikirim.
    bool Function(String uid)? isHeld,
  }) : _db = db,
       _networkInfo = networkInfo,
       _auth = auth,
       _firestore = firestore,
       _dispatchFn = dispatchFn ?? SyncDispatcher.dispatch,
       _recordError = recordError ?? _keCrashlytics,
       _dispatchTimeout = dispatchTimeout,
       _isHeld = isHeld ?? ((_) => false);

  final AppDatabase _db;
  final NetworkInfo _networkInfo;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final Future<void> Function(SyncQueueData, FirebaseFirestore) _dispatchFn;
  final void Function(Object, StackTrace) _recordError;
  final Duration _dispatchTimeout;
  final bool Function(String uid) _isHeld;

  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<User?>? _authSub;

  /// Putaran yang sedang berjalan (null = diam).
  Future<void>? _putaran;

  /// P2 — ada permintaan yang datang SAAT putaran berjalan.
  bool _susulan = false;

  /// K2c — pasangan id item dan kode galat yang sudah dicatat sesi ini. Kalau
  /// hanya per id, penolakan sesudah timeout tidak pernah tercatat.
  final _sudahDicatat = <(int, String)>{};

  /// Kiriman yang belum selesai, per id item. Timeout tidak membatalkan
  /// kiriman Firestore, jadi putaran berikutnya menunggu yang sama alih-alih
  /// mengirim salinan.
  final _berjalan = <int, _Kiriman>{};

  static void _keCrashlytics(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  void start() {
    _networkInfo.isConnected.then((online) {
      if (online) _jadwalkan();
    });
    _connectivitySub = _networkInfo.onConnectivityChanged.listen((online) {
      if (online) _jadwalkan();
    });
    _authSub = _auth.authStateChanges().listen((user) {
      if (user != null) _jadwalkan();
    });
  }

  void dispose() {
    _connectivitySub?.cancel();
    _authSub?.cancel();
  }

  /// R5 + P2 — selesai setelah SATU putaran yang dimulai SESUDAH permintaan
  /// ini, berhasil maupun gagal. Bila putaran lain sedang berjalan, satu
  /// putaran susulan dijadwalkan dan Future ini selesai setelahnya — tulisan
  /// yang diantrekan di tengah putaran tak menunggu pemicu berikutnya.
  /// Tanpa jaringan = selesai segera. Tak pernah melempar: galat saat memeriksa
  /// konektivitas (mis. `checkConnectivity()` melempar) diperlakukan sebagai
  /// offline — selesai segera, galat dicatat lewat `_recordError`.
  ///
  /// Pengecualian jaminan putaran susulan: bila `_prosesSekali` melempar galat
  /// DB, putaran berakhir saat itu juga walau `_susulan` menyala. Galat tetap
  /// dicatat dan peminta tetap selesai (tak melempar), tetapi TANPA jaminan
  /// ada putaran yang dimulai sesudah permintaannya — item yang masuk di
  /// tengah putaran itu menunggu pemicu berikutnya.
  Future<void> requestFlush() async {
    try {
      if (!await _networkInfo.isConnected) return;
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return;
    }
    await _jadwalkan();
  }

  /// §6.4f — dialog logout: masih ada perubahan (fitur APA PUN) yang belum naik?
  Future<bool> hasPendingItems() async =>
      (await (_db.select(_db.syncQueue)..limit(1)).get()).isNotEmpty;

  Future<void> _jadwalkan() {
    final berjalan = _putaran;
    if (berjalan != null) {
      _susulan = true;
      return berjalan;
    }
    return _putaran = _jalankan();
  }

  Future<void> _jalankan() async {
    try {
      do {
        _susulan = false;
        await _prosesSekali();
      } while (_susulan);
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
    } finally {
      _putaran = null;
    }
  }

  Future<void> _prosesSekali() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || !_bolehKirim(uid)) return;

    // K2b — urut id autoincrement, BUKAN createdAt: jam device bisa
    // dimundurkan sehingga item baru terkirim duluan.
    final items = await (_db.select(
      _db.syncQueue,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

    // K2a — path yang gagal di putaran ini menahan item berikutnya dengan
    // path SAMA (create gagal + delete berhasil = dokumen zombie); path lain
    // tetap jalan. Tak ada item yang terkirim lebih awal dari sebelumnya.
    final tertahan = <String>{};
    for (final item in items) {
      // Sesi bisa berakhir di tengah putaran.
      if (!_bolehKirim(uid)) return;
      final path = item.collectionPath;
      if (tertahan.contains(path)) continue;
      // Milik akun lain: bukan untuk dikirim, bukan untuk dibuang. Yang salah
      // bentuk diteruskan supaya dibuang di bawah.
      if (!path.startsWith('users/$uid/') && !isMalformedSyncPath(path)) {
        continue;
      }
      // Daftarnya dibaca di awal putaran; item bisa dibuang sesudahnya (mis.
      // pembatalan streak yang ditarik lagi). Tidak boleh ada `await` di
      // antara pembacaan ini dan `_kirimItem`.
      if (!await _masihAda(item.id)) continue;
      if (!_bolehKirim(uid)) return;
      try {
        await _kirimItem(item, uid);
      } catch (e, stack) {
        switch (_tanganiGagal(item, e, stack)) {
          case _Nasib.hentikan:
            return;
          case _Nasib.tahanPath:
            tertahan.add(path);
          case _Nasib.buang:
            await _hapus(item.id);
        }
      }
    }
  }

  Future<bool> _masihAda(int id) async =>
      await (_db.select(
        _db.syncQueue,
      )..where((t) => t.id.equals(id))).getSingleOrNull() !=
      null;

  /// V16 — jaringan "tersambung" yang membuang paket membuat `set()`
  /// menggantung selamanya; batas ini yang melepaskan putarannya.
  Future<void> _kirimItem(SyncQueueData item, String uid) {
    final k = _berjalan[item.id] ??= _mulai(item, uid);
    k.ditunggu = true;
    return k.selesai.timeout(
      _dispatchTimeout,
      onTimeout: () {
        k.ditunggu = false;
        throw TimeoutException('kiriman antrean', _dispatchTimeout);
      },
    );
  }

  _Kiriman _mulai(SyncQueueData item, String uid) {
    final epoch = _db.sessionEpoch;
    // Epoch ikut dicocokkan: akun yang sama bisa keluar lalu masuk lagi, dan
    // id item baru bisa sama dengan id yang lama.
    bool sah() => _bolehKirim(uid) && _db.sessionEpoch == epoch;
    final k = _Kiriman();
    k.selesai = Future.sync(() => _dispatchFn(item, _firestore))
        .then((_) async {
          if (sah()) await _setelahTerkirim(item);
        })
        .whenComplete(() => _berjalan.remove(item.id));
    // Hasil yang datang sesudah batas waktu tidak punya penunggu lagi.
    unawaited(
      k.selesai.then(
        (_) {
          if (!k.ditunggu && sah()) _jadwalkan();
        },
        onError: (Object e, StackTrace s) {
          if (!k.ditunggu && sah()) _tanganiGagal(item, e, s);
        },
      ),
    );
    return k;
  }

  /// Satu-satunya klasifikasi kegagalan, tepat waktu maupun terlambat.
  _Nasib _tanganiGagal(SyncQueueData item, Object e, StackTrace s) {
    if (e is ArgumentError) {
      // #252: salah bentuk, mencoba lagi tidak akan menolong.
      _recordError(
        Exception(
          'SyncQueue item malformed, dibuang: ${item.itemId} — ${e.message}',
        ),
        s,
      );
      return _Nasib.buang;
    }
    final kode = e is FirebaseException ? e.code : '${e.runtimeType}';
    if (_sudahDicatat.add((item.id, kode))) _recordError(tanpaIsi(e), s);
    final jaringan =
        e is TimeoutException ||
        e is FirebaseException &&
            const {
              'unavailable',
              'deadline-exceeded',
              'resource-exhausted',
              'unauthenticated',
            }.contains(e.code);
    // `permission-denied` BUKAN permanen: App Check yang gagal memakai kode
    // yang sama dengan penolakan rules (E32).
    return jaringan ? _Nasib.hentikan : _Nasib.tahanPath;
  }

  bool _bolehKirim(String uid) =>
      !_db.sessionSealed && _auth.currentUser?.uid == uid && !_isHeld(uid);

  /// P1 — hapus item + tandai barisnya tersinkron dalam SATU transaksi Drift.
  /// Tidak menandai bila itemnya sudah dibuang pihak lain, atau masih ada item
  /// ber-path sama (perubahan susulan yang belum naik tak boleh tertutupi).
  Future<void> _setelahTerkirim(SyncQueueData item) => _db.transaction(
    () async {
      if (await _hapus(item.id) == 0) return;
      if (item.operation == SyncOperation.delete) return;
      final path = item.collectionPath;
      final masihAda =
          await (_db.select(_db.syncQueue)
                ..where((t) => t.collectionPath.equals(path))
                ..limit(1))
              .get();
      if (masihAda.isNotEmpty) return;

      final txId = transactionIdFromSyncPath(path);
      final hari = streakDayKeyFromSyncPath(path);
      final minggu = challengeWeekKeyFromSyncPath(path);
      if (txId != null) {
        await (_db.update(
          _db.transactions,
        )..where((t) => t.txId.equals(txId))).write(
          TransactionsCompanion(
            isSynced: const Value(true),
            syncedAt: Value(DateTime.now()),
          ),
        );
      } else if (hari != null) {
        // Streak dan tantangan punya jalur kirim langsung, jadi isinya bisa
        // sudah berganti tanpa item baru. Tandai hanya isi yang dikirim.
        final kapan = _waktu(item, 'markedAt');
        if (kapan == null) return;
        await (_db.update(_db.streakDayMarks)
              ..where((t) => t.dayKey.equals(hari) & t.markedAt.equals(kapan)))
            .write(const StreakDayMarksCompanion(isSynced: Value(true)));
      } else if (minggu != null) {
        final kapan = _waktu(item, 'updatedAt');
        if (kapan == null) return;
        await (_db.update(_db.weeklyChallenges)..where(
              (t) => t.weekKey.equals(minggu) & t.updatedAt.equals(kapan),
            ))
            .write(const WeeklyChallengesCompanion(isSynced: Value(true)));
      }
    },
  );

  static DateTime? _waktu(SyncQueueData item, String kolom) {
    final ms = (jsonDecode(item.data) as Map<String, dynamic>)[kolom];
    return ms is int
        ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        : null;
  }

  Future<int> _hapus(int id) =>
      (_db.delete(_db.syncQueue)..where((t) => t.id.equals(id))).go();
}
