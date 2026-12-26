import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:penyintas_app/features/auth/data/models/user_model.dart';
import 'package:penyintas_app/features/auth/data/services/google_sign_in_service.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';

import '../../../../helpers/firestore_doc_mock.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

class MockUserCredential extends Mock implements UserCredential {}

class MockUserInfo extends Mock implements UserInfo {}

class MockFirebaseFunctions extends Mock implements FirebaseFunctions {}

class MockGoogleSignInService extends Mock implements GoogleSignInService {}

class MockCallable extends Mock implements HttpsCallable {}

class MockCallableResult extends Mock implements HttpsCallableResult<dynamic> {}

class FakeAuthCredential extends Fake implements AuthCredential {}

/// Dokumen profil yang tidak bisa dibaca sesudah Auth berhasil.
final _bacaanGagal =
    <(String, Future<DocumentSnapshot<Map<String, dynamic>>> Function())>[
      (
        'macet',
        () => Completer<DocumentSnapshot<Map<String, dynamic>>>().future,
      ),
      (
        'galat',
        () async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        ),
      ),
    ];

class _Metadata extends Mock implements UserMetadata {}

void main() {
  late MockFirebaseAuth auth;
  late FakeFirebaseFirestore firestore;
  late MockFirebaseFunctions functions;
  late MockGoogleSignInService googleService;
  late AuthRemoteDataSourceImpl datasource;
  late MockUser user;
  late MockUserCredential credential;

  setUpAll(() => registerFallbackValue(FakeAuthCredential()));

  setUp(() {
    auth = MockFirebaseAuth();
    firestore = FakeFirebaseFirestore();
    functions = MockFirebaseFunctions();
    googleService = MockGoogleSignInService();
    datasource = AuthRemoteDataSourceImpl(
      auth: auth,
      firestore: firestore,
      functions: functions,
      googleSignInService: googleService,
    );
    user = MockUser();
    credential = MockUserCredential();

    when(() => credential.user).thenReturn(user);
    when(() => user.uid).thenReturn('uid-1');
    when(() => user.email).thenReturn('a@b.com');
    when(() => user.displayName).thenReturn('Andi');
    when(() => user.photoURL).thenReturn(null);
    when(() => user.emailVerified).thenReturn(false);
    when(() => user.providerData).thenReturn(const []);
    final metadata = _Metadata();
    when(() => metadata.creationTime).thenReturn(DateTime(2025, 3, 4));
    when(() => user.metadata).thenReturn(metadata);
    when(() => user.updateDisplayName(any())).thenAnswer((_) async {});
    when(() => user.sendEmailVerification()).thenAnswer((_) async {});
    when(() => auth.setLanguageCode(any())).thenAnswer((_) async {});
  });

  group('signUp — B4 kirim email verifikasi', () {
    setUp(() {
      when(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential);
    });

    test('memanggil sendEmailVerification setelah akun dibuat', () async {
      await datasource.signUp(
        email: 'a@b.com',
        password: 'rahasia123',
        name: 'Andi',
      );
      verify(() => user.sendEmailVerification()).called(1);
    });

    test('set languageCode sebelum kirim bila diberikan', () async {
      await datasource.signUp(
        email: 'a@b.com',
        password: 'rahasia123',
        name: 'Andi',
        languageCode: 'id',
      );
      verify(() => auth.setLanguageCode('id')).called(1);
    });

    test(
      'gagal kirim verifikasi TIDAK menggagalkan register (non-fatal)',
      () async {
        when(
          () => user.sendEmailVerification(),
        ).thenThrow(FirebaseAuthException(code: 'too-many-requests'));
        final model = await datasource.signUp(
          email: 'a@b.com',
          password: 'rahasia123',
          name: 'Andi',
        );
        expect(model.uid, 'uid-1');
      },
    );

    test(
      'model hasil signUp: emailVerified false, hasPasswordProvider true',
      () async {
        final model = await datasource.signUp(
          email: 'a@b.com',
          password: 'rahasia123',
          name: 'Andi',
        );
        expect(model.emailVerified, isFalse);
        expect(model.hasPasswordProvider, isTrue);
      },
    );
  });

  group('signIn — flag dari FirebaseAuth User', () {
    test(
      'flag terisi dari credential.user (fallback tanpa doc Firestore)',
      () async {
        final pwdInfo = MockUserInfo();
        when(() => pwdInfo.providerId).thenReturn('password');
        when(() => user.providerData).thenReturn([pwdInfo]);
        when(() => user.emailVerified).thenReturn(false);
        when(
          () => auth.signInWithEmailAndPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        ).thenAnswer((_) async => credential);

        final model = await datasource.signIn(
          email: 'a@b.com',
          password: 'rahasia123',
        );
        expect(model.emailVerified, isFalse);
        expect(model.hasPasswordProvider, isTrue);
      },
    );

    test('flag juga terisi saat dokumen Firestore ADA', () async {
      await firestore.collection('users').doc('uid-1').set({
        'email': 'a@b.com',
        'displayName': 'Andi',
        'createdAt': DateTime(2026),
      });
      final pwdInfo = MockUserInfo();
      when(() => pwdInfo.providerId).thenReturn('password');
      when(() => user.providerData).thenReturn([pwdInfo]);
      when(
        () => auth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential);

      final model = await datasource.signIn(
        email: 'a@b.com',
        password: 'rahasia123',
      );
      expect(model.hasPasswordProvider, isTrue);
      expect(model.emailVerified, isFalse);
    });
  });

  group('sendEmailVerification (resend dari banner)', () {
    test('tanpa sesi → AuthException', () async {
      when(() => auth.currentUser).thenReturn(null);
      await expectLater(
        datasource.sendEmailVerification(),
        throwsA(isA<AuthException>()),
      );
    });

    test('dengan sesi → kirim + set languageCode', () async {
      when(() => auth.currentUser).thenReturn(user);
      await datasource.sendEmailVerification(languageCode: 'id');
      verify(() => auth.setLanguageCode('id')).called(1);
      verify(() => user.sendEmailVerification()).called(1);
    });

    test('too-many-requests → AuthException dengan pesan tenang', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => user.sendEmailVerification(),
      ).thenThrow(FirebaseAuthException(code: 'too-many-requests'));
      await expectLater(
        datasource.sendEmailVerification(),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('reloadCurrentUser (refresh status verified)', () {
    test('tanpa sesi → null', () async {
      when(() => auth.currentUser).thenReturn(null);
      expect(await datasource.reloadCurrentUser(), isNull);
    });

    test('reload gagal (offline) → null, tanpa throw', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => user.reload(),
      ).thenThrow(FirebaseAuthException(code: 'network-request-failed'));
      expect(await datasource.reloadCurrentUser(), isNull);
    });

    test('sukses → model dengan flag terbaru', () async {
      final pwdInfo = MockUserInfo();
      when(() => pwdInfo.providerId).thenReturn('password');
      when(() => user.providerData).thenReturn([pwdInfo]);
      when(() => user.emailVerified).thenReturn(true); // baru saja verifikasi
      when(() => user.reload()).thenAnswer((_) async {});
      when(() => auth.currentUser).thenReturn(user);

      final model = await datasource.reloadCurrentUser();
      expect(model, isNotNull);
      expect(model!.emailVerified, isTrue);
      expect(model.hasPasswordProvider, isTrue);
    });
  });

  group('signInWithGoogle', () {
    setUp(() {
      when(
        () => auth.signInWithCredential(any()),
      ).thenAnswer((_) async => credential);
      when(() => user.emailVerified).thenReturn(true);
    });

    setUpAll(() {
      registerFallbackValue(GoogleAuthProvider.credential(idToken: 'x'));
    });

    test('user batal (service return null) → null tanpa error', () async {
      when(() => googleService.getIdToken()).thenAnswer((_) async => null);
      expect(await datasource.signInWithGoogle(), isNull);
      verifyNever(() => auth.signInWithCredential(any()));
    });

    test('Google: login tidak menulis dokumen apa pun', () async {
      when(() => googleService.getIdToken()).thenAnswer((_) async => 'token-1');

      final model = await datasource.signInWithGoogle();

      expect(model!.uid, 'uid-1');
      expect(model.displayName, 'Andi');
      expect(model.emailVerified, isTrue);
      expect(model.hasPasswordProvider, isFalse);
      final doc = await firestore.collection('users').doc('uid-1').get();
      expect(doc.exists, isFalse);
    });

    test('Google: dokumen belum lengkap → user dari Auth', () async {
      await firestore.collection('users').doc('uid-1').set({'fcmToken': 't'});
      when(() => googleService.getIdToken()).thenAnswer((_) async => 'token-1');
      final model = await datasource.signInWithGoogle();
      expect(model!.displayName, 'Andi');
      expect(model.email, 'a@b.com');
    });

    for (final (nama, baca) in _bacaanGagal) {
      test('Google: $nama, Auth sukses → user dari Auth', () async {
        when(
          () => googleService.getIdToken(),
        ).thenAnswer((_) async => 'token-1');
        final m = dokumenTunggal(cuplikan(null));
        when(() => m.doc.get(any())).thenAnswer((_) => baca());
        when(() => m.doc.get()).thenAnswer((_) => baca());
        final model = await AuthRemoteDataSourceImpl(
          auth: auth,
          firestore: m.firestore,
          functions: functions,
          googleSignInService: googleService,
          profileTimeout: const Duration(milliseconds: 20),
        ).signInWithGoogle().timeout(const Duration(seconds: 2));
        expect(model!.uid, 'uid-1');
        expect(model.displayName, 'Andi');
      });
    }

    test('Google: signInWithCredential gagal → tetap AuthException', () async {
      when(() => googleService.getIdToken()).thenAnswer((_) async => 'token-1');
      when(
        () => auth.signInWithCredential(any()),
      ).thenThrow(FirebaseAuthException(code: 'user-disabled'));
      await expectLater(
        datasource.signInWithGoogle(),
        throwsA(isA<AuthException>()),
      );
    });

    test('user existing → baca dokumen, TIDAK menimpa createdAt', () async {
      await firestore.collection('users').doc('uid-1').set({
        'email': 'a@b.com',
        'displayName': 'Andi Lama',
        'createdAt': DateTime(2025),
      });
      when(() => googleService.getIdToken()).thenAnswer((_) async => 'token-1');

      final model = await datasource.signInWithGoogle();

      expect(model!.displayName, 'Andi Lama');
      expect(model.createdAt.year, 2025);
    });

    test('kegagalan service (bukan batal) → AuthException', () async {
      when(
        () => googleService.getIdToken(),
      ).thenThrow(Exception('play services'));
      await expectLater(
        datasource.signInWithGoogle(),
        throwsA(isA<AuthException>()),
      );
    });

    test(
      'email-already-in-use saat signUp → copy mengarahkan ke Google (spec §7)',
      () async {
        when(
          () => auth.createUserWithEmailAndPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        ).thenThrow(FirebaseAuthException(code: 'email-already-in-use'));
        await expectLater(
          datasource.signUp(
            email: 'a@b.com',
            password: 'rahasia123',
            name: 'Andi',
          ),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              contains('Google'),
            ),
          ),
        );
      },
    );
  });

  group('reauthenticateWithGoogle', () {
    test(
      'user batal (idToken null) → return false tanpa panggil reauth',
      () async {
        when(() => auth.currentUser).thenReturn(user);
        when(() => googleService.getIdToken()).thenAnswer((_) async => null);

        final result = await datasource.reauthenticateWithGoogle();

        expect(result, isFalse);
        verifyNever(() => user.reauthenticateWithCredential(any()));
      },
    );

    test(
      'sukses → reauthenticateWithCredential dipanggil, return true',
      () async {
        when(() => auth.currentUser).thenReturn(user);
        when(
          () => googleService.getIdToken(),
        ).thenAnswer((_) async => 'id-token-1');
        when(
          () => user.reauthenticateWithCredential(any()),
        ).thenAnswer((_) async => credential);

        final result = await datasource.reauthenticateWithGoogle();

        expect(result, isTrue);
        verify(() => user.reauthenticateWithCredential(any())).called(1);
      },
    );

    test('user-mismatch → AuthException pesan akun Google berbeda', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => googleService.getIdToken(),
      ).thenAnswer((_) async => 'id-token-1');
      when(
        () => user.reauthenticateWithCredential(any()),
      ).thenThrow(FirebaseAuthException(code: 'user-mismatch'));

      expect(
        () => datasource.reauthenticateWithGoogle(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('berbeda'),
          ),
        ),
      );
    });

    test('belum login → AuthException', () async {
      when(() => auth.currentUser).thenReturn(null);

      expect(
        () => datasource.reauthenticateWithGoogle(),
        throwsA(isA<AuthException>()),
      );
    });

    test('getIdToken melempar exception → AuthException', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => googleService.getIdToken(),
      ).thenThrow(Exception('play services'));

      expect(
        () => datasource.reauthenticateWithGoogle(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Gagal menghubungi Google'),
          ),
        ),
      );
    });
  });

  group('signIn — Firestore tidak boleh menahan login', () {
    AuthRemoteDataSourceImpl dengan(FirebaseFirestore fs) =>
        AuthRemoteDataSourceImpl(
          auth: auth,
          firestore: fs,
          functions: functions,
          googleSignInService: googleService,
          profileTimeout: const Duration(milliseconds: 20),
        );

    void authMenjawab(Future<UserCredential> Function() jawab) => when(
      () => auth.signInWithEmailAndPassword(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) => jawab());

    for (final (nama, baca) in _bacaanGagal) {
      test('$nama, Auth sukses → user dari data Auth', () async {
        authMenjawab(() async => credential);
        final m = dokumenTunggal(cuplikan(null));
        when(() => m.doc.get(any())).thenAnswer((_) => baca());
        when(() => m.doc.get()).thenAnswer((_) => baca());

        final model = await dengan(m.firestore)
            .signIn(email: 'a@b.com', password: 'rahasia123')
            .timeout(const Duration(seconds: 2));

        expect(model.uid, 'uid-1');
        expect(model.email, 'a@b.com');
        expect(model.displayName, 'Andi');
      });
    }

    test('kata sandi salah → tetap AuthException', () async {
      authMenjawab(
        () async => throw FirebaseAuthException(code: 'wrong-password'),
      );
      await expectLater(
        dengan(firestore).signIn(email: 'a@b.com', password: 'x'),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('callDeleteAccount', () {
    late MockCallable callable;
    setUp(() {
      callable = MockCallable();
      when(() => functions.httpsCallable('deleteAccount')).thenReturn(callable);
    });

    test('berhasil → selesai normal', () async {
      when(
        () => callable.call<dynamic>(),
      ).thenAnswer((_) async => MockCallableResult());
      await expectLater(datasource.callDeleteAccount(), completes);
    });

    // Server menolak sebelum menyentuh data (delete_account.js).
    for (final kode in ['unauthenticated', 'failed-precondition']) {
      test('$kode → ditolak dengan pesan server', () async {
        when(() => callable.call<dynamic>()).thenThrow(
          FirebaseFunctionsException(code: kode, message: 'Login dulu.'),
        );
        await expectLater(
          datasource.callDeleteAccount(),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              'Login dulu.',
            ),
          ),
        );
      });
    }

    // `internal` termasuk: data dihapus lebih dulu, baru user Auth.
    for (final kode in [
      'internal',
      'deadline-exceeded',
      'unavailable',
      'unknown',
    ]) {
      test('$kode → belum diketahui', () async {
        when(
          () => callable.call<dynamic>(),
        ).thenThrow(FirebaseFunctionsException(code: kode, message: 'x'));
        await expectLater(
          datasource.callDeleteAccount(),
          throwsA(isA<AccountDeletionUncertainException>()),
        );
      });
    }

    test('galat plugin → belum diketahui', () async {
      when(() => callable.call<dynamic>()).thenThrow(StateError('x'));
      await expectLater(
        datasource.callDeleteAccount(),
        throwsA(isA<AccountDeletionUncertainException>()),
      );
    });
  });

  group('accountStatus', () {
    setUp(() => when(() => auth.currentUser).thenReturn(user));

    test('reload sukses → exists', () async {
      when(() => user.reload()).thenAnswer((_) async {});
      expect(await datasource.accountStatus(), AccountStatus.exists);
    });

    // `user-token-expired` juga muncul saat password diganti di HP lain.
    const harapan = {
      'user-not-found': AccountStatus.deleted,
      'user-token-expired': AccountStatus.unknown,
      'user-disabled': AccountStatus.unknown,
      'network-request-failed': AccountStatus.unknown,
    };
    for (final MapEntry(key: kode, value: status) in harapan.entries) {
      test('$kode → ${status.name}', () async {
        when(() => user.reload()).thenThrow(FirebaseAuthException(code: kode));
        expect(await datasource.accountStatus(), status);
      });
    }

    test('galat lain atau tanpa user → unknown', () async {
      when(() => user.reload()).thenThrow(StateError('x'));
      expect(await datasource.accountStatus(), AccountStatus.unknown);
      when(() => auth.currentUser).thenReturn(null);
      expect(await datasource.accountStatus(), AccountStatus.unknown);
    });
  });

  group('ensureProfile', () {
    late DocumentReference<Map<String, dynamic>> dok;
    late bool boleh;
    final dibuat = DateTime.utc(2026, 3, 4);

    setUp(() {
      boleh = true;
      dok = firestore.collection('users').doc('uid-1');
      final metadata = _Metadata();
      when(() => metadata.creationTime).thenReturn(dibuat);
      when(() => user.metadata).thenReturn(metadata);
      when(() => user.reload()).thenAnswer((_) async {});
      when(() => auth.currentUser).thenReturn(user);
    });

    Future<void> jalankan([FirebaseFirestore? fs]) => AuthRemoteDataSourceImpl(
      auth: auth,
      firestore: fs ?? firestore,
      functions: functions,
      googleSignInService: googleService,
    ).ensureProfile(mayWrite: (uid) => boleh && uid == 'uid-1');

    test('dokumen tidak ada → profil dibuat, createdAt dari Auth', () async {
      await jalankan();
      final isi = (await dok.get()).data()!;
      expect(isi['email'], 'a@b.com');
      expect(isi['displayName'], 'Andi');
      expect((isi['createdAt'] as Timestamp).toDate().toUtc(), dibuat);
      expect(isi.containsKey('photoUrl'), isFalse);
    });

    test('hanya fcmToken → profil dilengkapi, fcmToken tetap ada', () async {
      await dok.set({'fcmToken': 'tok'});
      await jalankan();
      final isi = (await dok.get()).data()!;
      expect(isi['fcmToken'], 'tok');
      expect(isi['email'], 'a@b.com');
      expect(isi['createdAt'], isNotNull);
    });

    test('isi yang sudah ada tidak ditimpa', () async {
      await dok.set({'displayName': 'Nama Pilihanku', 'email': ''});
      await jalankan();
      final isi = (await dok.get()).data()!;
      expect(isi['displayName'], 'Nama Pilihanku');
      expect(isi['email'], 'a@b.com');
    });

    test('sudah lengkap → tidak menulis dan reload tidak dipanggil', () async {
      final lengkap = {
        'email': 'lama@b.com',
        'createdAt': Timestamp.fromDate(DateTime.utc(2025)),
      };
      await dok.set(lengkap);
      await jalankan();
      expect((await dok.get()).data(), lengkap);
      verifyNever(() => user.reload());
    });

    test('nama di Auth kosong → field nama tidak ditulis', () async {
      for (final nama in [null, '']) {
        await dok.delete();
        when(() => user.displayName).thenReturn(nama);
        await jalankan();
        final isi = (await dok.get()).data()!;
        expect(isi.containsKey('displayName'), isFalse);
        expect(isi['createdAt'], isNotNull);
      }
    });

    test('reload gagal (akun dihapus dari HP lain, atau offline) → tidak '
        'menulis', () async {
      for (final kode in ['user-not-found', 'network-request-failed']) {
        when(
          () => user.reload(),
        ).thenAnswer((_) async => throw FirebaseAuthException(code: kode));
        await expectLater(jalankan(), throwsA(anything));
        expect((await dok.get()).exists, isFalse);
      }
    });

    test('uid berganti atau akun ditahan selagi memeriksa → tidak '
        'menulis', () async {
      when(() => user.reload()).thenAnswer((_) async => boleh = false);
      await jalankan();
      expect((await dok.get()).exists, isFalse);
    });

    test(
      'transaksi gagal → melempar, tidak menulis di luar transaksi',
      () async {
        final m = dokumenTunggal(cuplikan(null));
        when(() => m.doc.get()).thenAnswer((_) async => cuplikan(null));
        when(
          () => m.firestore.runTransaction<void>(any()),
        ).thenAnswer((_) async => throw FirebaseException(plugin: 'fs'));
        await expectLater(
          jalankan(m.firestore),
          throwsA(isA<FirebaseException>()),
        );
        verifyNever(() => m.doc.set(any()));
        verifyNever(() => m.doc.set(any(), any()));
      },
    );

    test('tidak ada yang login → tidak apa-apa', () async {
      when(() => auth.currentUser).thenReturn(null);
      await jalankan();
      expect((await dok.get()).exists, isFalse);
    });
  });

  group('profil saat startup tidak menunggu tanpa batas', () {
    AuthRemoteDataSourceImpl buat(FirebaseFirestore fs) =>
        AuthRemoteDataSourceImpl(
          auth: auth,
          firestore: fs,
          functions: functions,
          googleSignInService: googleService,
          startupProfileTimeout: const Duration(milliseconds: 20),
          signUpWriteTimeout: const Duration(milliseconds: 20),
        );
    final cara =
        <String, Future<UserModel?> Function(AuthRemoteDataSourceImpl)>{
          'getCurrentUser': (d) => d.getCurrentUser(),
          'authStateChanges': (d) => d.authStateChanges.first,
          'reloadCurrentUser': (d) => d.reloadCurrentUser(),
        };
    setUp(() {
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
      when(() => user.reload()).thenAnswer((_) async {});
    });

    for (final MapEntry(key: nama, value: panggil) in cara.entries) {
      for (final (sebab, baca) in _bacaanGagal) {
        test('$nama: Firestore $sebab → user dari Auth, createdAt = '
            'creationTime', () async {
          final m = dokumenTunggal(cuplikan(null));
          when(() => m.doc.get(any())).thenAnswer((_) => baca());
          when(() => m.doc.get()).thenAnswer((_) => baca());
          final model = await panggil(
            buat(m.firestore),
          ).timeout(const Duration(seconds: 2));
          expect(model!.displayName, 'Andi');
          expect(model.email, 'a@b.com');
          expect(model.createdAt, DateTime(2025, 3, 4));
        });
      }

      test('$nama: dokumen hanya berisi fcmToken → nama dan email dari '
          'Auth', () async {
        await firestore.doc('users/uid-1').set({'fcmToken': 't'});
        final model = await panggil(buat(firestore));
        expect(model!.displayName, 'Andi');
        expect(model.email, 'a@b.com');
      });

      test('$nama: profil lengkap → isi dokumen yang dipakai', () async {
        await firestore.doc('users/uid-1').set({
          'email': 'a@b.com',
          'displayName': 'Nama Pilihan',
          'createdAt': DateTime(2024),
        });
        final model = await panggil(buat(firestore));
        expect(model!.displayName, 'Nama Pilihan');
        expect(model.createdAt.year, 2024);
      });
    }

    test('batas bawaan startup lebih pendek dari jeda splash', () {
      expect(
        datasource.startupProfileTimeout,
        lessThan(const Duration(milliseconds: 2500)),
      );
    });
  });

  group('signUp — tulisan profil', () {
    setUp(
      () => when(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential),
    );
    AuthRemoteDataSourceImpl buat(FirebaseFirestore fs) =>
        AuthRemoteDataSourceImpl(
          auth: auth,
          firestore: fs,
          functions: functions,
          googleSignInService: googleService,
          signUpWriteTimeout: const Duration(milliseconds: 20),
        );
    Future<UserModel> daftar(FirebaseFirestore fs) => buat(fs)
        .signUp(email: 'a@b.com', password: 'rahasia123', name: 'Andi')
        .timeout(const Duration(seconds: 2));

    for (final (nama, tulis) in <(String, Future<void> Function())>[
      ('macet', () => Completer<void>().future),
      (
        'galat',
        () async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        ),
      ),
    ]) {
      test('tulis profil $nama → tetap mengembalikan user', () async {
        registerFallbackValue(<String, dynamic>{});
        registerFallbackValue(SetOptions(merge: true));
        final m = dokumenTunggal(cuplikan(null));
        when(() => m.doc.set(any(), any())).thenAnswer((_) => tulis());
        when(() => m.doc.set(any())).thenAnswer((_) => tulis());
        expect((await daftar(m.firestore)).uid, 'uid-1');
      });
    }

    test('field lain di users/{uid} tidak terhapus', () async {
      await firestore.doc('users/uid-1').set({'fcmToken': 't'});
      await daftar(firestore);
      final isi = (await firestore.doc('users/uid-1').get()).data()!;
      expect(isi['fcmToken'], 't');
      expect(isi['displayName'], 'Andi');
    });
  });
}
