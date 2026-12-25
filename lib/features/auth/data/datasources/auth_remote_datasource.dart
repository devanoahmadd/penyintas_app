import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/features/auth/data/models/user_model.dart';
import 'package:penyintas_app/features/auth/data/services/google_sign_in_service.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';

abstract class AuthRemoteDataSource {
  Future<UserModel> signIn({required String email, required String password});
  Future<UserModel> signUp({
    required String email,
    required String password,
    required String name,
    String? languageCode,
  });
  Future<void> signOut();
  Future<UserModel?> getCurrentUser();
  Stream<UserModel?> get authStateChanges;
  Future<void> reauthenticate({required String password});

  /// Re-auth via Google untuk akun tanpa provider password (#254).
  /// Return false bila user MEMBATALKAN dialog — bukan error.
  Future<bool> reauthenticateWithGoogle();

  /// [AuthException] = ditolak sebelum ada yang terhapus.
  /// [AccountDeletionUncertainException] = hasilnya belum diketahui.
  Future<void> callDeleteAccount();

  /// Tidak pernah melempar.
  Future<AccountStatus> accountStatus();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> sendEmailVerification({String? languageCode});
  Future<UserModel?> reloadCurrentUser();

  /// null = user MEMBATALKAN dialog Google (bukan kegagalan).
  Future<UserModel?> signInWithGoogle();

  /// Melengkapi `users/{uid}` bila belum lengkap. [mayWrite] ditanya tepat
  /// sebelum menulis. Melempar bila gagal.
  Future<void> ensureProfile({required bool Function(String uid) mayWrite});
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl({
    required this.auth,
    required this.firestore,
    required this.functions,
    required this.googleSignInService,
    this.profileTimeout = const Duration(seconds: 3),
  });

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final FirebaseFunctions functions;
  final GoogleSignInService googleSignInService;

  /// Batas menunggu dokumen `users/{uid}` sesudah Auth berhasil.
  final Duration profileTimeout;

  @override
  Future<UserModel> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return await _profilSesudahLogin(credential.user!, email: email);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException();
    }
  }

  @override
  Future<UserModel> signUp({
    required String email,
    required String password,
    required String name,
    String? languageCode,
  }) async {
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await credential.user!.updateDisplayName(name);

      // B4: kirim email verifikasi — non-fatal, user bisa resend dari banner.
      try {
        if (languageCode != null) await auth.setLanguageCode(languageCode);
        await credential.user!.sendEmailVerification();
      } catch (e, s) {
        try {
          FirebaseCrashlytics.instance.recordError(e, s);
        } catch (_) {}
      }

      final model = UserModel(
        uid: credential.user!.uid,
        email: email,
        displayName: name,
        createdAt: DateTime.now(),
        emailVerified: false, // baru register — pasti belum verifikasi
        hasPasswordProvider: true, // jalur ini selalu email/password
      );

      await firestore
          .collection('users')
          .doc(model.uid)
          .set(model.toFirestore());

      return model;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException();
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await auth.signOut();
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException('Gagal keluar. Coba lagi.');
    }
  }

  @override
  Future<UserModel?> getCurrentUser() async {
    final user = auth.currentUser;
    if (user == null) return null;
    try {
      final doc = await firestore.collection('users').doc(user.uid).get();
      if (doc.exists) {
        return UserModel.fromFirestore(
          doc,
          emailVerified: user.emailVerified,
          hasPasswordProvider: _hasPasswordProvider(user),
        );
      }
      return UserModel(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? '',
        photoUrl: user.photoURL,
        createdAt: DateTime.now(),
        emailVerified: user.emailVerified,
        hasPasswordProvider: _hasPasswordProvider(user),
      );
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const ServerException();
    }
  }

  @override
  Stream<UserModel?> get authStateChanges {
    return auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      try {
        final doc = await firestore.collection('users').doc(user.uid).get();
        if (doc.exists) {
          return UserModel.fromFirestore(
            doc,
            emailVerified: user.emailVerified,
            hasPasswordProvider: _hasPasswordProvider(user),
          );
        }
      } catch (_) {}
      return UserModel(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? '',
        photoUrl: user.photoURL,
        createdAt: DateTime.now(),
        emailVerified: user.emailVerified,
        hasPasswordProvider: _hasPasswordProvider(user),
      );
    });
  }

  @override
  Future<void> reauthenticate({required String password}) async {
    final user = auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi tidak ditemukan. Login ulang.');
    }
    try {
      final email = user.email;
      if (email == null) {
        throw const AuthException(
          'Akun ini tidak mendukung konfirmasi password. Hubungi dukungan.',
        );
      }
      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseCode(e.code));
    }
  }

  @override
  Future<bool> reauthenticateWithGoogle() async {
    final user = auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi tidak ditemukan. Login ulang.');
    }
    final String? idToken;
    try {
      idToken = await googleSignInService.getIdToken();
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException('Gagal menghubungi Google. Coba lagi ya.');
    }
    if (idToken == null) return false; // user membatalkan dialog — bukan error
    try {
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await user.reauthenticateWithCredential(credential);
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-mismatch') {
        throw const AuthException(
          'Akun Google yang dipilih berbeda dengan akun yang sedang login.',
        );
      }
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      // Non-FirebaseAuthException (mis. PlatformException) — tanpa ini bocor
      // ke catch generik repository jadi UnknownFailure ('kesalahan yang tidak
      // diketahui'). Pola sama signInWithGoogle di file yang sama.
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException('Gagal konfirmasi lewat Google. Coba lagi ya.');
    }
  }

  @override
  Future<void> callDeleteAccount() async {
    try {
      await functions.httpsCallable('deleteAccount').call();
    } catch (e, s) {
      // Hanya dua kode ini yang dilempar server sebelum menyentuh data.
      // `internal` tidak: data dihapus lebih dulu, baru user Auth-nya.
      if (e is FirebaseFunctionsException &&
          (e.code == 'unauthenticated' || e.code == 'failed-precondition')) {
        throw AuthException(e.message ?? 'Gagal menghapus akun.');
      }
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AccountDeletionUncertainException();
    }
  }

  @override
  Future<AccountStatus> accountStatus() async {
    try {
      final user = auth.currentUser;
      if (user == null) return AccountStatus.unknown;
      await user.reload();
      return AccountStatus.exists;
    } on FirebaseAuthException catch (e) {
      // `user-token-expired` juga muncul saat password diganti di HP lain,
      // jadi bukan bukti akunnya terhapus.
      return e.code == 'user-not-found'
          ? AccountStatus.deleted
          : AccountStatus.unknown;
    } catch (_) {
      return AccountStatus.unknown;
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // user-not-found: jangan bocorkan. Return normal = same UX as success.
      // Firebase Auth tidak expose info apakah email terdaftar — kita match itu.
      if (e.code == 'user-not-found') return;
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException();
    }
  }

  @override
  Future<void> sendEmailVerification({String? languageCode}) async {
    final user = auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi tidak ditemukan. Login ulang.');
    }
    try {
      if (languageCode != null) await auth.setLanguageCode(languageCode);
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException();
    }
  }

  @override
  Future<UserModel?> reloadCurrentUser() async {
    final user = auth.currentUser;
    if (user == null) return null;
    try {
      await user.reload();
    } catch (_) {
      return null; // reload oportunistik — gagal = pertahankan status lama
    }
    final fresh = auth.currentUser;
    if (fresh == null) return null;
    try {
      final doc = await firestore.collection('users').doc(fresh.uid).get();
      if (doc.exists) {
        return UserModel.fromFirestore(
          doc,
          emailVerified: fresh.emailVerified,
          hasPasswordProvider: _hasPasswordProvider(fresh),
        );
      }
    } catch (_) {}
    return UserModel(
      uid: fresh.uid,
      email: fresh.email ?? '',
      displayName: fresh.displayName ?? '',
      photoUrl: fresh.photoURL,
      createdAt: DateTime.now(),
      emailVerified: fresh.emailVerified,
      hasPasswordProvider: _hasPasswordProvider(fresh),
    );
  }

  @override
  Future<UserModel?> signInWithGoogle() async {
    final String? idToken;
    try {
      idToken = await googleSignInService.getIdToken();
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException('Gagal masuk dengan Google. Coba lagi ya.');
    }
    if (idToken == null) return null; // user membatalkan dialog — bukan error

    try {
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await auth.signInWithCredential(credential);
      return await _profilSesudahLogin(userCredential.user!);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseCode(e.code));
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s);
      } catch (_) {}
      throw const AuthException('Gagal masuk dengan Google. Coba lagi ya.');
    }
  }

  /// Auth sudah berhasil: Firestore yang macet atau galat tidak boleh mengubah
  /// login sukses menjadi pesan gagal. Tidak pernah menulis; profil yang belum
  /// lengkap diurus [ensureProfile].
  Future<UserModel> _profilSesudahLogin(User user, {String email = ''}) async {
    try {
      final doc = await firestore
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(profileTimeout);
      if (_profilLengkap(doc)) {
        return UserModel.fromFirestore(
          doc,
          emailVerified: user.emailVerified,
          hasPasswordProvider: _hasPasswordProvider(user),
        );
      }
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
      } catch (_) {}
    }
    return UserModel(
      uid: user.uid,
      email: user.email ?? email,
      displayName: user.displayName ?? '',
      photoUrl: user.photoURL,
      createdAt: DateTime.now(),
      emailVerified: user.emailVerified,
      hasPasswordProvider: _hasPasswordProvider(user),
    );
  }

  /// Dokumen bisa ada tanpa profil: token FCM menulisnya lebih dulu.
  static bool _profilLengkap(DocumentSnapshot<Map<String, dynamic>> doc) =>
      doc.data()?['createdAt'] != null;

  @override
  Future<void> ensureProfile({
    required bool Function(String uid) mayWrite,
  }) async {
    final user = auth.currentUser;
    if (user == null) return;
    final ref = firestore.collection('users').doc(user.uid);
    if (_profilLengkap(await ref.get())) return;

    // ID token masih berlaku sampai satu jam sesudah akun dihapus dari HP
    // lain; tanpa ini nama dan email akun itu tertulis lagi.
    await user.reload();

    // Transaksi selalu dijawab server dan gagal saat offline, jadi "belum
    // diketahui" tidak dianggap "tidak ada".
    await firestore.runTransaction<void>((tx) async {
      final doc = await tx.get(ref);
      if (_profilLengkap(doc) || !mayWrite(user.uid)) return;
      final isi = doc.data() ?? const {};
      final segar = auth.currentUser ?? user;
      final dibuat = segar.metadata.creationTime;
      bool kosong(Object? nilai) => nilai == null || nilai == '';
      final profil = {
        for (final MapEntry(:key, :value) in {
          'email': segar.email,
          'displayName': segar.displayName,
          'photoUrl': segar.photoURL,
        }.entries)
          if (!kosong(value) && kosong(isi[key])) key: value,
        'createdAt': dibuat == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(dibuat),
      };
      // Dokumen yang sudah ada bisa memuat token FCM.
      doc.exists ? tx.update(ref, profil) : tx.set(ref, profil);
    });
  }

  // Deteksi apakah akun punya provider email/password (bukan hanya Google).
  static bool _hasPasswordProvider(User user) =>
      user.providerData.any((p) => p.providerId == 'password');

  static String _mapFirebaseCode(String code) => switch (code) {
    'email-already-in-use' =>
      'Email ini sudah terdaftar. Coba masuk langsung, atau pakai tombol Google.',
    // user-not-found digabung agar tidak bocorkan info email terdaftar
    // (anti user-enumeration). Pesan signup 'email-already-in-use' di bawah
    // dipertahankan karena UX-nya memang perlu memberi tahu — kini juga
    // menyertakan alternatif tombol Google.
    'wrong-password' ||
    'invalid-credential' ||
    'user-not-found' => 'Email atau password salah. Coba lagi ya.',
    'invalid-email' => 'Format email tidak valid.',
    'weak-password' => 'Password terlalu lemah. Gunakan minimal 8 karakter.',
    'too-many-requests' => 'Terlalu banyak percobaan. Tunggu sebentar ya.',
    'network-request-failed' => 'Tidak ada koneksi. Periksa internet kamu.',
    'user-disabled' => 'Akun ini dinonaktifkan. Hubungi dukungan.',
    'requires-recent-login' =>
      'Sesi kamu sudah habis. Login ulang untuk melanjutkan.',
    _ => 'Terjadi kesalahan. Coba lagi.',
  };
}
