import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';

/// `checking`: sedang ditanyakan, atau sudah pasti terhapus tetapi pengguna
/// belum keluar. `incomplete`: akunnya masih ada walau server sudah lewat
/// batas kerjanya.
enum DeletionWait { none, checking, unknown, incomplete }

/// Memastikan nasib akun yang permintaan hapusnya tidak terjawab. Didengar
/// router, jadi layar penahan muncul dan hilang sendiri.
///
/// Uid selalu diambil dari PENANDA: SDK Auth mengeluarkan pengguna sendiri
/// begitu server menjawab akunnya tidak ada.
class AccountDeletionResolver extends ChangeNotifier {
  AccountDeletionResolver({
    required AccountDeletionMarker marker,
    required AuthRepository repository,
    required String? Function() currentUid,
    required Stream<String?> uidChanges,
    required Stream<List<ConnectivityResult>> connectivityChanges,
    required Future<void> Function() protectLocalData,
    required void Function(String uid) onReleased,
    DateTime Function()? clock,
    this.trustAfter = const Duration(minutes: 2),
    this.recheckEvery = const Duration(seconds: 15),
    this.checkTimeout = const Duration(seconds: 10),
  }) : _marker = marker,
       _repository = repository,
       _currentUid = currentUid,
       _uidChanges = uidChanges,
       _connectivityChanges = connectivityChanges,
       _protectLocalData = protectLocalData,
       _onReleased = onReleased,
       _clock = clock ?? DateTime.now;

  final AccountDeletionMarker _marker;
  final AuthRepository _repository;
  final String? Function() _currentUid;
  final Stream<String?> _uidChanges;
  final Stream<List<ConnectivityResult>> _connectivityChanges;

  /// Selesai SEBELUM penanda dilepas: router menjalankan bootstrap begitu
  /// penanda hilang, dan tarikan dari cloud yang kosong menghapus catatan.
  final Future<void> Function() _protectLocalData;
  final void Function(String uid) _onReleased;
  final DateTime Function() _clock;

  /// Server bisa masih bekerja: batas `deleteAccount` 60 detik.
  final Duration trustAfter;
  final Duration recheckEvery;
  final Duration checkTimeout;

  final _pasti = StreamController<String>.broadcast();
  StreamSubscription<String?>? _uidSub;
  StreamSubscription<List<ConnectivityResult>>? _koneksiSub;
  Timer? _pewaktu;
  Future<AccountStatus>? _pemeriksaan;
  DeletionWait _wait = DeletionWait.none;

  /// Uid yang kepastiannya sudah dikirim, supaya tidak terkirim dua kali.
  String? _terkirim;
  bool _melepas = false;
  bool _selesai = false;

  DeletionWait get wait => _wait;
  bool get isWaiting => _wait != DeletionWait.none;

  /// Uid yang data lokalnya harus disapu. Pelanggan baru langsung menerima
  /// yang belum tuntas.
  Stream<String> get confirmed => Stream.multi((c) {
    final uid = _terkirim;
    if (uid != null && _marker.isHeld(uid)) c.add(uid);
    final sub = _pasti.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });

  /// Menangani penanda dari proses sebelumnya. [wait] sudah benar begitu
  /// metode ini kembali, jadi router tidak sempat membuka rute lain.
  void start() {
    _uidSub = _uidChanges.listen(_saatUidBerubah, onError: (_) {});
    _koneksiSub = _connectivityChanges.listen((hasil) {
      if (hasil.any((r) => r != ConnectivityResult.none)) _periksaOtomatis();
    }, onError: (_) {});
    final penanda = _marker.current;
    if (penanda == null) return;
    if (_sudahPasti(penanda)) {
      _nyatakanPasti(penanda.uid);
    } else {
      unawaited(enterWaiting());
    }
  }

  /// Dari AuthBloc: jawaban server tidak jelas. Memeriksa sekali, lalu
  /// berkala sampai pasti.
  Future<AccountStatus> enterWaiting() {
    if (_marker.current == null) return Future.value(AccountStatus.unknown);
    _terkirim = null; // permintaan baru, kepastian baru
    _pewaktu?.cancel();
    _pewaktu = Timer.periodic(recheckEvery, (_) => _periksaOtomatis());
    return check();
  }

  /// Tidak pernah melempar.
  Future<AccountStatus> check() {
    if (_marker.current != null) _ubah(DeletionWait.checking);
    return _periksa();
  }

  void onResumed() => _periksaOtomatis();

  /// Tanpa `checking`, supaya layar tidak berkedip tiap [recheckEvery].
  void _periksaOtomatis() {
    if (isWaiting) unawaited(_periksa());
  }

  Future<AccountStatus> _periksa() {
    final berjalan = _pemeriksaan;
    if (berjalan != null) return berjalan;
    final baru = _sekali();
    _pemeriksaan = baru;
    baru.whenComplete(() => _pemeriksaan = null).ignore();
    return baru;
  }

  Future<AccountStatus> _sekali() async {
    final awal = _marker.current;
    if (awal == null) return AccountStatus.unknown;
    if (_sudahPasti(awal)) {
      _nyatakanPasti(awal.uid);
      return AccountStatus.deleted;
    }

    var status = AccountStatus.unknown;
    try {
      status = await _repository.accountStatus().timeout(checkTimeout);
    } catch (e, s) {
      _log(e, s);
    }

    // Penanda bisa berganti selama menunggu (diulang, dilepas).
    final kini = _marker.current;
    if (kini == null) return status;
    if (status == AccountStatus.deleted || _sudahPasti(kini)) {
      _nyatakanPasti(kini.uid);
      return AccountStatus.deleted;
    }
    if (status == AccountStatus.exists) {
      final lama = _clock().difference(kini.requestedAt);
      if (lama.isNegative) {
        // Jam HP dimundurkan: mulai lagi dari sekarang.
        unawaited(_marker.mark(kini.uid, DeletionStage.requested));
      }
      _ubah(
        lama >= trustAfter ? DeletionWait.incomplete : DeletionWait.unknown,
      );
    } else if (_wait != DeletionWait.incomplete) {
      _ubah(DeletionWait.unknown);
    }
    return status;
  }

  bool _sudahPasti(AccountDeletion d) =>
      d.stage == DeletionStage.confirmed || _currentUid() != d.uid;

  void _saatUidBerubah(String? uid) {
    final penanda = _marker.current;
    if (penanda == null) {
      _pewaktu?.cancel();
      _ubah(DeletionWait.none);
    } else if (uid != penanda.uid) {
      _nyatakanPasti(penanda.uid);
    }
  }

  void _nyatakanPasti(String uid) {
    _pewaktu?.cancel();
    if (_marker.current?.stage == DeletionStage.requested) {
      unawaited(_marker.mark(uid, DeletionStage.confirmed));
    }
    // Selama uid-nya masih ada, router tidak boleh membuka Beranda.
    _ubah(_currentUid() == uid ? DeletionWait.checking : DeletionWait.none);
    if (_terkirim == uid || _selesai) return;
    _terkirim = uid;
    _pasti.add(uid);
  }

  /// "Kembali ke app": hanya saat [DeletionWait.incomplete]. `false` = tetap
  /// menunggu.
  Future<bool> release() async {
    final uid = _marker.current?.uid;
    if (uid == null || _wait != DeletionWait.incomplete || _melepas) {
      return false;
    }
    _melepas = true;
    try {
      await _protectLocalData();
      // Akunnya bisa terbukti terhapus selama menunggu.
      if (_wait != DeletionWait.incomplete || !_marker.isHeld(uid)) {
        return false;
      }
      await _marker.clear();
      _pewaktu?.cancel();
      _ubah(DeletionWait.none);
      _onReleased(uid);
      return true;
    } catch (e, s) {
      _log(e, s);
      return false;
    } finally {
      _melepas = false;
    }
  }

  void _ubah(DeletionWait baru) {
    if (_selesai || _wait == baru) return;
    _wait = baru;
    notifyListeners();
  }

  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
    } catch (_) {}
  }

  @override
  void dispose() {
    _selesai = true;
    _pewaktu?.cancel();
    _uidSub?.cancel();
    _koneksiSub?.cancel();
    _pasti.close();
    super.dispose();
  }
}
