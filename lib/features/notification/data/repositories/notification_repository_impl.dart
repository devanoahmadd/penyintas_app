import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/push_preference_local_datasource.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl({
    required NotificationLocalDatasource local,
    required NotificationRemoteDatasource remote,
    required TokenOwnerStore owner,
    required String? Function() currentUid,
    required PushPreferenceLocalDatasource push,
    required OutboxWriter outbox,
    required SessionGuard session,
    bool Function(String uid)? isHeld,
    Duration waitLimit = const Duration(seconds: 10),
    Duration pushReadLimit = const Duration(seconds: 5),
  }) : _local = local,
       _remote = remote,
       _owner = owner,
       _currentUid = currentUid,
       _isHeld = isHeld ?? ((_) => false),
       _push = push,
       _outbox = outbox,
       _session = session,
       _waitLimit = waitLimit,
       _pushReadLimit = pushReadLimit;

  final NotificationLocalDatasource _local;
  final NotificationRemoteDatasource _remote;
  final TokenOwnerStore _owner;
  final String? Function() _currentUid;

  /// Akun yang sedang menunggu kepastian hapus akun tidak boleh didaftarkan.
  final bool Function(String uid) _isHeld;
  final PushPreferenceLocalDatasource _push;
  final OutboxWriter _outbox;
  final SessionGuard _session;
  final Duration _waitLimit;
  final Duration _pushReadLimit;

  /// Catat error ke Crashlytics, aman saat Firebase belum siap (mis. di test).
  static void _logError(Object e, StackTrace stack) {
    try {
      FirebaseCrashlytics.instance.recordError(e, stack);
    } catch (_) {}
  }

  @override
  Future<Either<Failure, bool>> requestPermission() async {
    try {
      final granted = await _local.requestPermission();
      return Right(granted);
    } catch (e, s) {
      _logError(e, s);
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> scheduleDailyReminder({
    required int hour,
    required int minute,
  }) async {
    try {
      await _local.scheduleDailyReminder(hour: hour, minute: minute);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> cancelDailyReminder() async {
    try {
      await _local.cancelDailyReminder();
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> cancelAllScheduled() async {
    try {
      await _local.cancelAllScheduled();
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  /// Ekor antrean operasi token perangkat; tidak pernah melempar.
  Future<void> _giliran = Future.value();

  /// Naik di tiap logout. Pendaftaran yang dimulai sebelumnya tidak sah lagi.
  int _generasi = 0;

  /// Penghapusan token yang belum selesai, dipakai bersama.
  Future<void>? _penghapusan;

  Future<T> _bergiliran<T>(Future<T> Function() kerja) {
    final hasil = _giliran.then((_) => kerja());
    _giliran = hasil.then<void>((_) {}, onError: (_) {});
    return hasil;
  }

  /// Pemilik dikosongkan di sini, bukan oleh pemanggil, supaya penghapusan
  /// yang selesai sesudah pemanggil berhenti menunggu tetap tercatat.
  Future<void> _hapusTokenPerangkat() {
    final berjalan = _penghapusan;
    if (berjalan != null) return berjalan;
    final baru = _hapusLaluKosongkanPemilik();
    _penghapusan = baru;
    baru.whenComplete(() => _penghapusan = null).ignore();
    return baru;
  }

  Future<void> _hapusLaluKosongkanPemilik() async {
    await _remote.deleteToken();
    await _owner.clear();
  }

  @override
  Future<Either<Failure, void>> registerToken(String uid) async {
    final generasi = _generasi;
    bool sah() =>
        generasi == _generasi && _currentUid() == uid && !_isHeld(uid);
    try {
      final token = await _bergiliran(() async {
        if (!sah()) return null;
        // Penghapusan yang selesai belakangan bisa mematikan token baru, jadi
        // tidak ada pendaftaran selama ia masih berjalan. Gagalnya bukan
        // urusan di sini: pemilik yang tersisa diperiksa di bawah.
        final berjalan = _penghapusan;
        if (berjalan != null) {
          await berjalan
              .then<void>((_) {}, onError: (_) {})
              .timeout(_waitLimit);
        }
        final pemilik = await _owner.read();
        if (pemilik != null && pemilik != uid) {
          await _hapusTokenPerangkat().timeout(_waitLimit);
        }
        if (!sah()) return null;
        await _owner.write(uid);
        if (!sah()) return null;
        return _remote.getFcmToken().timeout(_waitLimit);
      });
      if (token == null || !sah()) return const Right(null);
      // Di luar giliran: Firestore yang macet tidak boleh menahan logout.
      await _remote
          .registerToken(uid, token, stillValid: sah)
          .timeout(_waitLimit);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(ServerFailure(e.toString()));
    }
  }

  /// Token perangkat dihapus lebih dulu: itu saja sudah menghentikan
  /// notifikasi akun lama. Dokumennya bergantung pada Firestore dan boleh
  /// tertinggal.
  @override
  Future<Either<Failure, void>> unregisterToken(String uid) async {
    _generasi++; // sebelum await pertama
    Failure? galat;
    void catat(Object e, StackTrace s) {
      _logError(e, s);
      galat ??= ServerFailure(e.toString());
    }

    String? token;
    late Future<void> hapus;
    await _bergiliran(() async {
      try {
        token = await _remote.getFcmToken().timeout(_waitLimit);
      } catch (e, s) {
        catat(e, s);
      }
      // Giliran dilepas begitu penghapusan dimulai; penunggu berikutnya
      // melihatnya lewat [_penghapusan].
      hapus = _hapusTokenPerangkat();
    });
    try {
      await hapus.timeout(_waitLimit);
    } catch (e, s) {
      catat(e, s);
    }

    final nilai = token;
    if (nilai != null) {
      try {
        await _remote.unregisterToken(uid, nilai);
      } catch (e, s) {
        catat(e, s);
      }
    }
    final g = galat;
    return g == null ? const Right(null) : Left(g);
  }

  @override
  Future<Either<Failure, void>> releaseOrphanToken() async {
    try {
      Future<void>? hapus;
      await _bergiliran(() async {
        if (_currentUid() != null) return;
        hapus = _penghapusan;
        if (hapus != null) return;
        final pemilik = await _owner.read();
        if (pemilik == null || _currentUid() != null) return;
        hapus = _hapusTokenPerangkat();
      });
      await hapus?.timeout(_waitLimit);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(ServerFailure(e.toString()));
    }
  }

  /// Naik di awal tiap [setPushEnabled]. Cek antrean saja tidak cukup:
  /// perubahannya bisa sudah terkirim sebelum jawaban server yang lama tiba.
  int _pushWrites = 0;

  /// Perubahan pengguna selalu menang atas jawaban server yang diminta lebih
  /// dulu; yang dikembalikan adalah nilai yang tersimpan di HP.
  @override
  Future<Either<Failure, bool>> getPushEnabled(String uid) async {
    final tulisan = _pushWrites;
    final token = _session.capture();
    try {
      if (token != null && token.uid == uid && !await _push.hasPending(uid)) {
        try {
          final server = await _remote
              .getPushEnabled(uid)
              .timeout(_pushReadLimit);
          await _push.adopt(
            server,
            uid: uid,
            unchanged: () => _pushWrites == tulisan,
            ensureCurrent: () => _session.ensureCurrent(token),
          );
        } on SessionChangedException {
          // Jawaban akun lama; tidak disalin.
        } catch (e, s) {
          _logError(tanpaIsi(e), s);
        }
      }
      return Right(await _push.read() ?? true); // bawaan aktif
    } catch (e, s) {
      _logError(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, void>> setPushEnabled(String uid, bool enabled) {
    _pushWrites++; // sebelum await pertama
    return _outbox.write((tx) async {
      if (tx.uid != uid) tx.abort(const SessionChangedFailure());
      await _push.write(enabled);
      await tx.enqueue(
        path: 'settings/notifications',
        operation: SyncOperation.update,
        data: {
          'pushEnabled': enabled,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        },
      );
    }, onError: const UnknownFailure());
  }
}
