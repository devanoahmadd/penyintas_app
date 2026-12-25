import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/domain/entities/user_entity.dart';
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
    if (event.user != null) {
      // G1/K1 self-heal: daftar token tiap transisi ke Authenticated
      // (cold-launch restore, login, signup). Best-effort — jangan blok.
      unawaited(registerFcmToken(event.user!.uid));
      emit(Authenticated(event.user!));
    } else {
      emit(const Unauthenticated());
    }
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
  ) async {
    // G2: capture uid SAAT MASIH valid (sebelum emit AuthLoading & signOut).
    final current = state;
    final uid = current is Authenticated ? current.user.uid : null;

    emit(const AuthLoading());
    final wipeResult = await wipeLocalData(const WipeLocalDataParams());
    await wipeResult.fold((failure) async => emit(AuthError(failure.message)), (
      _,
    ) async {
      // G2: putus pemetaan device→akun SEBELUM signOut. Best-effort.
      if (uid != null) {
        try {
          await unregisterFcmToken(uid).timeout(unregisterTimeout);
        } catch (e, s) {
          _log(e, s);
        }
      }
      await _endSession();
      final signOutResult = await signOut(const NoParams());
      signOutResult.fold(
        (failure) => emit(AuthError(failure.message)),
        (_) => emit(const Unauthenticated()),
      );
    });
  }

  Future<void> _onDeleteAccountRequested(
    DeleteAccountRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _authSubscription?.cancel(); // prevent auth stream race
    _authSubscription = null;
    // #254d: subscription di-cancel di atas — hidupkan lagi APA PUN hasilnya
    // lewat `finally`, sehingga jaminannya struktural: exception tak terduga
    // dari mana pun di badan handler tidak bisa lagi meninggalkan bloc buta
    // terhadap perubahan auth-state seumur sesi. Sengaja TANPA `catch` —
    // exception tetap merambat seperti semula.
    // Cabang gagal: stream emit user saat ini → state pulih Authenticated
    // (gating DeleteAccountSheet benar saat dibuka ulang).
    // Cabang sukses: stream emit null → Unauthenticated duplikat (disuppress
    // Equatable) — tanpa efek samping.
    try {
      emit(const DeleteAccountInProgress());
      final result = await deleteAccount(
        DeleteAccountParams(password: event.password),
      );
      await result.fold(
        (failure) async => emit(DeleteAccountFailure(failure.message)),
        (_) async {
          // Hygiene C2 App Lock: akun sudah terhapus remote → PIN device-local
          // ikut dibersihkan (best-effort; JANGAN blokir alur bila gagal).
          try {
            await onAccountDeleted?.call();
          } catch (e, s) {
            _log(e, s);
          }
          // Hapus data lokal Drift
          final wipeResult = await wipeLocalData(const WipeLocalDataParams());
          await wipeResult.fold(
            (failure) async => emit(DeleteAccountFailure(failure.message)),
            (_) async {
              await _endSession();
              // Account already deleted — even if signOut fails, treat as logged out
              await signOut(const NoParams());
              emit(const Unauthenticated());
            },
          );
        },
      );
    } finally {
      add(const AuthCheckRequested());
    }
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
    _authSubscription?.cancel();
    return super.close();
  }
}
