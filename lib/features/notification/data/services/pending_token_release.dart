import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';

/// Melepas token perangkat yang pemiliknya bukan pengguna sekarang. Logout
/// bisa terlewat (app mati, offline, sesi dicabut dari HP lain), jadi pemilik
/// diperiksa lagi tiap kali ada kesempatan.
class PendingTokenRelease {
  PendingTokenRelease({
    required NotificationRepository repository,
    required TokenOwnerStore owner,
    required Stream<List<ConnectivityResult>> connectivityChanges,
    required Stream<String?> uidChanges,
    required String? Function() currentUid,
    List<Duration> retryDelays = const [
      Duration(seconds: 5),
      Duration(seconds: 30),
      Duration(minutes: 2),
    ],
  }) : _repository = repository,
       _owner = owner,
       _connectivityChanges = connectivityChanges,
       _uidChanges = uidChanges,
       _currentUid = currentUid,
       _retryDelays = retryDelays;

  final NotificationRepository _repository;
  final TokenOwnerStore _owner;
  final Stream<List<ConnectivityResult>> _connectivityChanges;
  final Stream<String?> _uidChanges;
  final String? Function() _currentUid;
  final List<Duration> _retryDelays;

  StreamSubscription<List<ConnectivityResult>>? _koneksiSub;
  StreamSubscription<String?>? _uidSub;
  Timer? _pewaktu;
  Future<void>? _berjalan;
  bool _susulan = false;
  bool _selesai = false;
  int _percobaanKe = 0;

  void start() {
    _koneksiSub = _connectivityChanges.listen((hasil) {
      if (hasil.any((r) => r != ConnectivityResult.none)) unawaited(attempt());
    }, onError: (_) {});
    _uidSub = _uidChanges.listen((uid) {
      if (uid == null) unawaited(attempt());
    }, onError: (_) {});
    // Stream koneksi dipakai bersama NetworkInfo: event awalnya tidak dijamin
    // sampai ke pendengar ini.
    unawaited(attempt());
  }

  void onResumed() => unawaited(attempt());

  /// Tidak pernah melempar.
  Future<void> attempt() {
    if (_selesai) return Future.value();
    _percobaanKe = 0;
    return _coba();
  }

  Future<void> _coba() {
    _pewaktu?.cancel();
    final berjalan = _berjalan;
    if (berjalan != null) {
      // Android mengabarkan "tersambung" sebelum internetnya terbukti jalan,
      // jadi kabar kedua tidak boleh hilang.
      _susulan = true;
      return berjalan;
    }
    return _berjalan = _jalankan();
  }

  Future<void> _jalankan() async {
    // Putaran tidak boleh selesai sebelum [_berjalan] terisi.
    await null;
    bool berhasil;
    do {
      _susulan = false;
      berhasil = await _sekali();
    } while (_susulan && !_selesai);
    _berjalan = null;
    if (berhasil || _selesai || _percobaanKe >= _retryDelays.length) return;
    _pewaktu = Timer(_retryDelays[_percobaanKe++], () => unawaited(_coba()));
  }

  Future<bool> _sekali() async {
    try {
      final pemilik = await _owner.read();
      if (pemilik == null) return true;
      final uid = _currentUid();
      if (uid == pemilik) return true;
      // registerToken menghapus token lama sebelum mendaftarkan yang baru.
      final hasil = uid == null
          ? await _repository.releaseOrphanToken()
          : await _repository.registerToken(uid);
      return hasil.isRight();
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _selesai = true;
    _pewaktu?.cancel();
    _koneksiSub?.cancel();
    _uidSub?.cancel();
  }
}
