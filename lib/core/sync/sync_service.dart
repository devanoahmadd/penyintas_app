import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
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

/// Cara satu putaran berakhir; menentukan timer berikutnya.
enum _Akhir {
  /// Semua item sudah dapat giliran.
  selesai,

  /// Jaringan, server, atau database bermasalah.
  terhenti,

  /// Database tersegel atau akunnya ditahan.
  terkunci,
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
    // Jam monotonik untuk jeda; test menggantinya.
    Duration Function()? elapsed,
    // Catatan untuk penjaga tarikan; null = tidak dicatat.
    SentPaths? sentPaths,
  }) : _db = db,
       _networkInfo = networkInfo,
       _auth = auth,
       _firestore = firestore,
       _dispatchFn = dispatchFn ?? SyncDispatcher.dispatch,
       _recordError = recordError ?? _keCrashlytics,
       _dispatchTimeout = dispatchTimeout,
       _isHeld = isHeld ?? ((_) => false),
       _elapsed = elapsed ?? _jamMonotonik(),
       _sentPaths = sentPaths;

  final AppDatabase _db;
  final NetworkInfo _networkInfo;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final Future<void> Function(SyncQueueData, FirebaseFirestore) _dispatchFn;
  final void Function(Object, StackTrace) _recordError;
  final Duration _dispatchTimeout;
  final bool Function(String uid) _isHeld;
  final SentPaths? _sentPaths;

  /// Semua jeda dihitung dari sini, bukan `DateTime.now()`: jam HP yang diubah
  /// tidak boleh memanjangkannya.
  final Duration Function() _elapsed;

  static Duration Function() _jamMonotonik() {
    final jam = Stopwatch()..start();
    return () => jam.elapsed;
  }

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

  /// Path yang ditolak server: berapa kali, dan kapan boleh dicoba lagi.
  final _ditolak = <String, ({int kali, Duration lagi})>{};

  /// Putaran berturut-turut yang gagal tanpa satu pun kiriman berhasil.
  int _gagalBeruntun = 0;

  /// Putaran ini sudah mengirim sesuatu.
  bool _adaTerkirim = false;

  /// Paling banyak satu.
  Timer? _timer;

  /// Hitungan timer yang lebih baru membatalkan yang masih membaca database.
  int _hitungan = 0;

  bool _disposed = false;

  static void _keCrashlytics(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// 5 detik, lalu tiga kali lipatnya tiap kali gagal, paling lama 15 menit.
  @visibleForTesting
  static Duration retryDelay(int attempt) {
    const maks = Duration(minutes: 15);
    if (attempt >= 5) return maks; // 3^attempt bisa meluap
    var detik = 5;
    for (var i = 0; i < attempt; i++) {
      detik *= 3;
    }
    return Duration(seconds: detik);
  }

  void start() {
    unawaited(_picu());
    _connectivitySub = _networkInfo.onConnectivityChanged.listen((online) {
      if (online) unawaited(_picu());
    });
    _authSub = _auth.authStateChanges().listen((user) {
      if (user != null) unawaited(_picu(cobaYangDitolak: true));
    });
  }

  /// App kembali ke depan. Timer Dart berhenti selama app dibekukan Android.
  void onResumed() => unawaited(_picu());

  void dispose() {
    _disposed = true;
    _batalkanTimer();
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
  /// Pengecualian jaminan putaran susulan: galat DB mengakhiri putaran saat itu
  /// juga. Peminta tetap selesai, dan itemnya menunggu timer.
  ///
  /// [manual] = diminta pengguna: path yang sedang ditahan karena ditolak
  /// server ikut dicoba.
  Future<void> requestFlush({bool manual = false}) =>
      _picu(cobaYangDitolak: manual);

  /// Satu-satunya pintu ke putaran baru. [langsung] = ada kejadian baru, bukan
  /// timer, jadi jedanya mulai dari awal.
  Future<void> _picu({
    bool langsung = true,
    bool cobaYangDitolak = false,
  }) async {
    if (_disposed) return;
    if (langsung) _gagalBeruntun = 0;
    if (cobaYangDitolak) _ditolak.clear();
    try {
      if (!await _networkInfo.isConnected) {
        _batalkanTimer(); // sambungan yang kembali memicu sendiri
        return;
      }
    } catch (e, s) {
      // Dicoba ulang terus, jadi cukup dicatat sekali. Id item mulai dari 1.
      if (_sudahDicatat.add((0, '${e.runtimeType}'))) {
        _recordError(tanpaIsi(e), s);
      }
      if (_putaran == null) await _aturTimer(_Akhir.terhenti);
      return;
    }
    if (_disposed) return;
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
    _batalkanTimer();
    var akhir = _Akhir.terhenti;
    try {
      do {
        _susulan = false;
        _adaTerkirim = false;
        akhir = await _prosesSekali();
      } while (_susulan);
    } catch (e, s) {
      akhir = _Akhir.terhenti;
      _recordError(tanpaIsi(e), s);
    } finally {
      // Dilepas SEBELUM menghitung timer: permintaan yang datang selama
      // hitungan itu harus memulai putaran, bukan menumpang yang sudah usai.
      _putaran = null;
    }
    await _aturTimer(akhir);
  }

  void _batalkanTimer() {
    _hitungan++;
    _timer?.cancel();
    _timer = null;
  }

  /// Memasang timer untuk sisa antrean. [ulang] = keadaan yang sama dihitung
  /// lagi, jadi jeda umumnya tidak naik.
  Future<void> _aturTimer(_Akhir akhir, {bool ulang = false}) async {
    _batalkanTimer();
    final hitungan = _hitungan;
    Duration? jeda;
    try {
      jeda = await _jedaBerikutnya(akhir, ulang: ulang);
    } catch (_) {
      // Database yang gagal dibaca sudah dicatat oleh putarannya.
      jeda = retryDelay(_gagalBeruntun);
    }
    if (_disposed || hitungan != _hitungan || jeda == null) return;
    _timer = Timer(jeda, () => unawaited(_picu(langsung: false)));
  }

  Future<Duration?> _jedaBerikutnya(_Akhir akhir, {required bool ulang}) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    final sisa = {
      for (final i in await _db.select(_db.syncQueue).get())
        if (i.collectionPath.startsWith('users/$uid/')) i.collectionPath,
    };
    if (sisa.isEmpty) return null;
    if (akhir == _Akhir.selesai) {
      final lagi = [for (final p in sisa) _ditolak[p]?.lagi].nonNulls;
      // Ada yang belum pernah ditolak (masuk sesudah putaran membaca antrean):
      // jangan menunggu jeda path lain.
      if (lagi.length < sisa.length) return retryDelay(0);
      final jeda = lagi.reduce((a, b) => a < b ? a : b) - _elapsed();
      return jeda.isNegative ? Duration.zero : jeda;
    }
    if (ulang) return retryDelay(_gagalBeruntun == 0 ? 0 : _gagalBeruntun - 1);
    return retryDelay(_adaTerkirim ? _gagalBeruntun : _gagalBeruntun++);
  }

  Future<_Akhir> _prosesSekali() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || !_bolehKirim(uid)) return _Akhir.terkunci;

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
      if (!_bolehKirim(uid)) return _Akhir.terkunci;
      final path = item.collectionPath;
      if (tertahan.contains(path)) continue;
      final ditolak = _ditolak[path];
      if (ditolak != null && ditolak.lagi > _elapsed()) continue;
      // Milik akun lain: bukan untuk dikirim, bukan untuk dibuang. Yang salah
      // bentuk diteruskan supaya dibuang di bawah.
      if (!path.startsWith('users/$uid/') && !isMalformedSyncPath(path)) {
        continue;
      }
      // Daftarnya dibaca di awal putaran; item bisa dibuang sesudahnya (mis.
      // pembatalan streak yang ditarik lagi). Tidak boleh ada `await` di
      // antara pembacaan ini dan `_kirimItem`.
      if (!await _masihAda(item.id)) continue;
      if (!_bolehKirim(uid)) return _Akhir.terkunci;
      try {
        await _kirimItem(item, uid);
      } catch (e, stack) {
        switch (_tanganiGagal(item, e, stack)) {
          case _Nasib.hentikan:
            return _Akhir.terhenti;
          case _Nasib.tahanPath:
            tertahan.add(path);
          case _Nasib.buang:
            await _hapus(item.id);
        }
      }
    }
    return _Akhir.selesai;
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
          if (!sah()) return;
          _adaTerkirim = true;
          _gagalBeruntun = 0;
          _ditolak.remove(item.collectionPath);
          await _setelahTerkirim(item);
        })
        .whenComplete(() => _berjalan.remove(item.id));
    // Hasil yang datang sesudah batas waktu tidak punya penunggu lagi.
    unawaited(
      k.selesai.then(
        (_) {
          if (!k.ditunggu && sah()) unawaited(_jadwalkan());
        },
        onError: (Object e, StackTrace s) {
          if (k.ditunggu || !sah()) return;
          final nasib = _tanganiGagal(item, e, s);
          // Putaran yang berjalan akan menghitung timernya sendiri.
          if (_putaran != null) return;
          unawaited(
            _aturTimer(
              nasib == _Nasib.hentikan ? _Akhir.terhenti : _Akhir.selesai,
              ulang: true,
            ),
          );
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
    if (jaringan) return _Nasib.hentikan;
    final kali = _ditolak[item.collectionPath]?.kali ?? 0;
    _ditolak[item.collectionPath] = (
      kali: kali + 1,
      lagi: _elapsed() + retryDelay(kali),
    );
    return _Nasib.tahanPath;
  }

  bool _bolehKirim(String uid) =>
      !_db.sessionSealed && _auth.currentUser?.uid == uid && !_isHeld(uid);

  /// P1 — hapus item + tandai barisnya tersinkron dalam SATU transaksi Drift.
  /// Tidak menandai bila itemnya sudah dibuang pihak lain, atau masih ada item
  /// ber-path sama (perubahan susulan yang belum naik tak boleh tertutupi).
  ///
  /// Path-nya dicatat di transaksi yang sama dengan hilangnya item itu, dan
  /// sebelum penjaga di bawah: kirimannya tetap sampai walau itemnya sudah
  /// dibuang.
  Future<void> _setelahTerkirim(SyncQueueData item) => _db.transaction(
    () async {
      _sentPaths?.record(item.collectionPath);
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
