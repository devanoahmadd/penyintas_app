import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';
import 'package:penyintas_app/features/auth/domain/entities/user_entity.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/auth/domain/usecases/get_current_user_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/google_sign_in_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_in_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_out_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_up_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/watch_auth_state_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/delete_account_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/reload_user_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/send_password_reset_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/wipe_local_data_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/register_fcm_token_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/unregister_fcm_token_usecase.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({
    required this.signIn,
    required this.signUp,
    required this.signOut,
    required this.getCurrentUser,
    required this.watchAuthState,
    required this.wipeLocalData,
    required this.deleteAccount,
    required this.googleSignIn,
    required this.sendPasswordReset,
    required this.registerFcmToken,
    required this.unregisterFcmToken,
    required this.reloadUser,
    required this.deletionMarker,
    required this.enterDeletionWait,
    required this.currentUid,
    required Stream<String> deletionConfirmed,
    this.onAccountDeleted,
    this.onSessionEnded,
    this.unregisterTimeout = const Duration(seconds: 5),
  }) : super(const AuthInitial()) {
    on<AuthCheckRequested>(_onAuthCheckRequested);
    on<SignInRequested>(_onSignInRequested);
    on<SignUpRequested>(_onSignUpRequested);
    on<SignOutRequested>(_onSignOutRequested);
    on<DeleteAccountRequested>(_onDeleteAccountRequested);
    on<GoogleSignInRequested>(_onGoogleSignInRequested);
    on<ForgotPasswordRequested>(_onForgotPasswordRequested);
    on<AuthUserReloadRequested>(_onAuthUserReloadRequested);
    on<_AuthStateChanged>(_onAuthStateChanged);
    on<_DeletionConfirmed>(_onDeletionConfirmed);
    _kepastianSub = deletionConfirmed.listen(
      (uid) => add(_DeletionConfirmed(uid)),
    );
  }

  final SignInUseCase signIn;
  final SignUpUseCase signUp;
  final SignOutUseCase signOut;
  final GetCurrentUserUseCase getCurrentUser;
  final WatchAuthStateUseCase watchAuthState;
  final WipeLocalDataUseCase wipeLocalData;
  final DeleteAccountUseCase deleteAccount;
  final GoogleSignInUseCase googleSignIn;
  final SendPasswordResetUseCase sendPasswordReset;
  final RegisterFcmTokenUseCase registerFcmToken;
  final UnregisterFcmTokenUseCase unregisterFcmToken;
  final ReloadUserUseCase reloadUser;
  final AccountDeletionMarker deletionMarker;

  /// Menahan app dan memeriksa nasib akun sekali (`AccountDeletionResolver`).
  final Future<AccountStatus> Function() enterDeletionWait;

  /// Uid menurut Firebase Auth, bukan menurut state bloc.
  final String? Function() currentUid;

  /// Hygiene C2 App Lock (spec §6): dipanggil best-effort setelah akun
  /// terhapus remote — PIN device-local milik akun mati ikut dibersihkan.
  final Future<void> Function()? onAccountDeleted;

  /// Dipanggil best-effort setelah data lokal dibersihkan — pada sign-out
  /// MAUPUN hapus akun — untuk melepas jejak sesi yang tersimpan di LUAR
  /// database, yakni notifikasi yang sudah terjadwal di OS.
  ///
  /// `wipeLocalData` tak bisa menjangkaunya: pengingat tagihan hidup di
  /// penjadwal sistem, bukan di Drift. Tanpa pembatalan ini akun berikutnya
  /// di device yang sama menerima pengingat tagihan milik akun sebelumnya.
  final Future<void> Function()? onSessionEnded;

  /// Pelepasan token perlu jaringan. Tanpa batas, "Keluar" saat offline
  /// menggantung sesudah data lokal terlanjur disapu.
  final Duration unregisterTimeout;

  StreamSubscription<UserEntity?>? _authSubscription;
  late final StreamSubscription<String> _kepastianSub;

  /// Terisi selama logout atau hapus akun berjalan; selesai saat ia berakhir.
  Completer<void>? _keluar;

  /// Uid yang alur keluarnya sudah dijalankan untuk permintaan hapus terakhir,
  /// supaya `signOut` yang terus gagal tidak berputar.
  final _sudahDikeluarkan = <String>{};

  // Crashlytics best-effort — wrap agar TAK pernah throw (mis. Firebase belum
  // init di unit test, atau plugin gagal). Pola sama dgn `settings_bloc.dart`
  // & `auth_repository_impl.dart`. Tanpa ini, error-path test bisa crash.
  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// Best-effort, sama seperti [unregisterFcmToken] dan [onAccountDeleted]:
  /// kegagalan melepas jejak sesi tak boleh menyandera pengguna di akun yang
  /// sudah ia tinggalkan.
  Future<void> _endSession() async {
    try {
      await onSessionEnded?.call();
    } catch (e, s) {
      _log(e, s);
    }
  }

  Future<void> _onAuthCheckRequested(
    AuthCheckRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _authSubscription?.cancel();
    _authSubscription = watchAuthState().listen(
      (user) => add(_AuthStateChanged(user)),
    );
  }

  void _onAuthStateChanged(_AuthStateChanged event, Emitter<AuthState> emit) {
    // State akhir ditentukan alur keluar sendiri; Login tidak boleh tampil
    // selagi sapuan masih berjalan. Sesudahnya AuthCheckRequested menyamakan.
    if (_keluar != null) return;
    final user = event.user;
    if (user == null) {
      emit(const Unauthenticated());
      return;
    }
    // Pembacaan profil bisa selesai sesudah pengguna itu keluar.
    if (user.uid != currentUid()) return;
    final penanda = deletionMarker.current;
    if (penanda?.uid == user.uid && penanda?.stage == DeletionStage.confirmed) {
      return;
    }
    // G1/K1 self-heal: daftar token tiap transisi ke Authenticated
    // (cold-launch restore, login, signup). Best-effort — jangan blok.
    unawaited(registerFcmToken(user.uid));
    emit(Authenticated(user));
  }

  Future<void> _onSignInRequested(
    SignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    final result = await signIn(
      SignInParams(email: event.email, password: event.password),
    );
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  Future<void> _onSignUpRequested(
    SignUpRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    final result = await signUp(
      SignUpParams(
        email: event.email,
        password: event.password,
        name: event.name,
        languageCode: event.languageCode,
      ),
    );
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  Future<void> _onAuthUserReloadRequested(
    AuthUserReloadRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (state is! Authenticated) return;
    final result = await reloadUser(const NoParams());
    // Guard race: event beda tipe berjalan interleaved di bloc — signOut bisa
    // selesai SAAT reload in-flight. Tanpa re-check ini, emit di bawah bisa
    // "menghidupkan kembali" sesi yang sudah logout.
    if (state is! Authenticated) return;
    result.fold(
      (_) {}, // oportunistik — gagal reload = pertahankan status lama
      (user) {
        if (user != null) emit(Authenticated(user));
      },
    );
  }

  Future<void> _onSignOutRequested(
    SignOutRequested event,
    Emitter<AuthState> emit,
  ) => _denganPenjaga(() async {
    emit(const SignOutInProgress());
    final akhir = await _keluarkan(currentUid());
    if (akhir != null) emit(akhir);
  });

  Future<void> _onDeleteAccountRequested(
    DeleteAccountRequested event,
    Emitter<AuthState> emit,
  ) => _denganPenjaga(() async {
    final uid = currentUid();
    _sudahDikeluarkan.clear();
    emit(const DeleteAccountInProgress());
    final hasil = await deleteAccount(
      DeleteAccountParams(password: event.password),
    );
    final galat = hasil.fold((f) => f, (_) => null);
    if (galat is AccountDeletionUncertainFailure) {
      if (await enterDeletionWait() != AccountStatus.deleted) {
        emit(const DeleteAccountPending());
        return;
      }
      emit(const DeleteAccountInProgress(finalizing: true));
    } else if (galat != null) {
      emit(DeleteAccountFailure(galat.message));
      return;
    }
    // Uid dari awal proses: SDK bisa sudah mengeluarkan pengguna.
    await _keluarkanAkunTerhapus(uid, emit);
  });

  /// Kepastian yang datang belakangan, juga saat pengguna sudah dikeluarkan
  /// SDK. Uid-nya dari penanda, bukan dari pengguna yang login.
  Future<void> _onDeletionConfirmed(
    _DeletionConfirmed event,
    Emitter<AuthState> emit,
  ) async {
    while (_keluar != null) {
      await _keluar!.future;
    }
    final uid = event.uid;
    if (!deletionMarker.isHeld(uid) || _sudahDikeluarkan.contains(uid)) return;
    final kini = currentUid();
    if (kini != null && kini != uid) {
      // Data di HP milik akun yang baru; DataOwnerGuard menyapu sisa akun lama
      // saat mengikatnya.
      await deletionMarker.clear();
      return;
    }
    await _denganPenjaga(() async {
      emit(const DeleteAccountInProgress(finalizing: true));
      await _keluarkanAkunTerhapus(uid, emit);
    });
  }

  /// Satu proses keluar pada satu waktu; permintaan lain diabaikan. State
  /// disamakan dengan Firebase Auth sesudahnya, apa pun hasilnya.
  Future<void> _denganPenjaga(Future<void> Function() kerja) async {
    if (_keluar != null) return;
    final selesai = _keluar = Completer<void>();
    try {
      await kerja();
    } finally {
      _keluar = null;
      selesai.complete();
      if (!isClosed) add(const AuthCheckRequested());
    }
  }

  Future<void> _keluarkanAkunTerhapus(
    String? uid,
    Emitter<AuthState> emit,
  ) async {
    if (uid != null) _sudahDikeluarkan.add(uid);
    // Hygiene C2 App Lock: akun sudah terhapus remote → PIN device-local ikut
    // dibersihkan (best-effort; JANGAN blokir alur bila gagal).
    try {
      await onAccountDeleted?.call();
    } catch (e, s) {
      _log(e, s);
    }
    final akhir = await _keluarkan(uid, akunTerhapus: true);
    if (akhir != null) emit(akhir);
  }

  /// Satu-satunya urutan keluar: sapu → lepas token → akhiri sesi → `signOut`.
  /// Mengembalikan state akhir; `null` = akun lain sudah login, jadi state
  /// mengikuti Firebase Auth.
  ///
  /// [akunTerhapus]: kegagalan hanya dicatat karena tidak ada akun untuk
  /// kembali, dan penandanya dihapus hanya bila semuanya tuntas. Sisanya
  /// diselesaikan `PendingExit`.
  Future<AuthState?> _keluarkan(
    String? uid, {
    bool akunTerhapus = false,
  }) async {
    var tersapu = true;
    if (uid != null) {
      final sapuan = await wipeLocalData(
        WipeLocalDataParams(
          signingOutUid: uid,
          keepSealedOnFailure: akunTerhapus,
        ),
      );
      final galat = sapuan.fold((f) => f, (_) => null);
      if (galat != null) {
        if (!akunTerhapus) return AuthError(galat.message);
        tersapu = false;
      }
      // G2: putus pemetaan device→akun SEBELUM signOut. Best-effort.
      try {
        await unregisterFcmToken(uid).timeout(unregisterTimeout);
      } catch (e, s) {
        _log(e, s);
      }
    }
    await _endSession();

    // Uid dibaca lagi: proses ini tidak boleh mengeluarkan sesi yang baru.
    final kini = currentUid();
    if (kini != null && kini != uid) return null;
    if (kini != null) {
      final hasil = await signOut(const NoParams());
      final galat = hasil.fold((f) => f, (_) => null);
      if (galat != null && !akunTerhapus) return AuthError(galat.message);
    }
    if (akunTerhapus &&
        tersapu &&
        uid != null &&
        deletionMarker.isHeld(uid) &&
        currentUid() != uid) {
      await deletionMarker.clear();
    }
    return const Unauthenticated();
  }

  Future<void> _onGoogleSignInRequested(
    GoogleSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    final result = await googleSignIn(const NoParams());
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (user) => user == null
          // User membatalkan dialog — kembali tenang, tanpa pesan error.
          ? emit(const Unauthenticated())
          : emit(Authenticated(user)),
    );
  }

  Future<void> _onForgotPasswordRequested(
    ForgotPasswordRequested event,
    Emitter<AuthState> emit,
  ) async {
    final result = await sendPasswordReset(
      SendPasswordResetParams(email: event.email),
    );
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(const PasswordResetEmailSent()),
    );
  }

  @override
  Future<void> close() {
    _kepastianSub.cancel();
    _authSubscription?.cancel();
    return super.close();
  }
}
