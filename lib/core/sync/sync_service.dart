import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/sync/sync_paths.dart';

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

  /// K2c — id item yang galat transiennya sudah dicatat sesi ini.
  final _sudahDicatat = <int>{};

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

    // #28 + K2c: buang item > 7 hari — KECUALI path split. Pengguna offline
    // lebih dari seminggu tak boleh kehilangan delete split (hidup lagi
    // lewat restore).
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final kedaluwarsa = await (_db.select(
      _db.syncQueue,
    )..where((t) => t.createdAt.isSmallerThanValue(cutoff))).get();
    for (final item in kedaluwarsa) {
      if (isSplitSyncPath(item.collectionPath)) continue;
      _recordError(
        Exception('SyncQueue item abandoned after 7 days: ${item.itemId}'),
        StackTrace.current,
      );
      await _hapus(item.id);
    }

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
      if (tertahan.contains(item.collectionPath)) continue;
      try {
        // V16 — Firestore (persistensi aktif) menahan set() sampai server
        // mengakui; jaringan "tersambung" yang membuang paket membuatnya
        // menggantung selamanya dan menahan antrean SEMUA fitur. Timeout =
        // transien (cabang catch umum): path ini tertahan, path lain jalan.
        await _dispatchFn(item, _firestore).timeout(_dispatchTimeout);
        await _setelahTerkirim(item);
      } on ArgumentError catch (e, stack) {
        // #252: item malformed tidak akan pernah bisa dikirim — purge
        // langsung + log sekali, jangan retry sampai TTL 7 hari.
        _recordError(
          Exception(
            'SyncQueue item malformed, dibuang: ${item.itemId} — ${e.message}',
          ),
          stack,
        );
        await _hapus(item.id);
      } catch (e, stack) {
        if (e is FirebaseException &&
            e.code == 'invalid-argument' &&
            isSplitSyncPath(item.collectionPath)) {
          // K2c Rev 11 — SATU-SATUNYA galat permanen path split. Klien sah tak
          // bisa memicunya (batas byte C2), jadi ini bug — buang + catat.
          _recordError(
            Exception(
              'SyncQueue item split ditolak permanen (invalid-argument), dibuang: ${item.itemId}',
            ),
            stack,
          );
          await _hapus(item.id);
        } else {
          // Transien, ATAU `permission-denied` — App Check yang gagal memakai
          // kode yang sama dengan penolakan rules, jadi BUKAN permanen (E32).
          tertahan.add(item.collectionPath);
          if (_sudahDicatat.add(item.id)) _recordError(tanpaIsi(e), stack);
        }
      }
    }
  }

  bool _bolehKirim(String uid) =>
      !_db.sessionSealed && _auth.currentUser?.uid == uid && !_isHeld(uid);

  /// P1 — hapus item + tandai transaksi tersinkron dalam SATU transaksi
  /// Drift. Hanya bila tak ada lagi item ber-path sama (perubahan susulan
  /// yang belum naik tak boleh tertutupi).
  Future<void> _setelahTerkirim(SyncQueueData item) =>
      _db.transaction(() async {
        await _hapus(item.id);
        if (item.operation == SyncOperation.delete) return;
        final txId = transactionIdFromSyncPath(item.collectionPath);
        if (txId == null) return;
        final masihAda =
            await (_db.select(_db.syncQueue)
                  ..where((t) => t.collectionPath.equals(item.collectionPath))
                  ..limit(1))
                .get();
        if (masihAda.isNotEmpty) return;
        await (_db.update(
          _db.transactions,
        )..where((t) => t.txId.equals(txId))).write(
          TransactionsCompanion(
            isSynced: const Value(true),
            syncedAt: Value(DateTime.now()),
          ),
        );
      });

  Future<void> _hapus(int id) =>
      (_db.delete(_db.syncQueue)..where((t) => t.id.equals(id))).go();
}
