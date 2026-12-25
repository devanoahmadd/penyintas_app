part of 'auth_bloc.dart';

sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

final class AuthInitial extends AuthState {
  const AuthInitial();
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

final class Authenticated extends AuthState {
  final UserEntity user;
  const Authenticated(this.user);

  @override
  List<Object> get props => [user];
}

final class Unauthenticated extends AuthState {
  const Unauthenticated();
}

final class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);

  @override
  List<Object> get props => [message];
}

/// Logout sedang berjalan. Terpisah dari [AuthLoading] supaya lapisan pemblokir
/// tidak muncul saat login.
final class SignOutInProgress extends AuthState {
  const SignOutInProgress();
}

final class DeleteAccountInProgress extends AuthState {
  const DeleteAccountInProgress({this.finalizing = false});

  /// Akunnya sudah dinyatakan terhapus lewat layar penahan, jadi tidak ada
  /// sheet yang menampilkan proses dan hasilnya. `SignOutOverlay` yang
  /// melakukannya.
  final bool finalizing;

  @override
  List<Object> get props => [finalizing];
}

final class DeleteAccountFailure extends AuthState {
  final String message;
  const DeleteAccountFailure(this.message);

  @override
  List<Object> get props => [message];
}

/// Server belum memastikan akunnya terhapus; router menampilkan layar penahan.
final class DeleteAccountPending extends AuthState {
  const DeleteAccountPending();
}

final class PasswordResetEmailSent extends AuthState {
  const PasswordResetEmailSent();
}
