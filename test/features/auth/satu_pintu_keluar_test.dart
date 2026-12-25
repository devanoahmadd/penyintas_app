import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `signOut` yang dipanggil langsung melewati sapuan data, pelepasan token,
/// dan pembatalan pengingat.
final _polaSignOut = RegExp(r'(?<!this)\.\s*signOut\b');

void main() {
  final berkas = {
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
        f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
  };

  Iterable<String> pemakai(Pattern pola) => berkas.entries
      .where((e) => e.value.contains(pola))
      .map((e) => e.key.split('/').last);

  test('signOut hanya disebut di file yang diizinkan', () {
    const diizinkan = {
      'auth_remote_datasource.dart',
      'auth_repository_impl.dart',
      'sign_out_usecase.dart',
      'injection_container.dart',
    };
    expect(pemakai(_polaSignOut).toSet().difference(diizinkan), isEmpty);
  });

  test('injection_container: signOut hanya lewat AuthRepository', () {
    final pernyataan = berkas['lib/core/di/injection_container.dart']!
        .split(';')
        .where((p) => p.contains(_polaSignOut))
        .toList();
    expect(pernyataan, hasLength(1));
    expect(pernyataan.single, contains('sl<AuthRepository>().signOut()'));
    expect(pernyataan.single, isNot(contains('FirebaseAuth')));
  });

  test('pola menangkap keempat bentuk', () {
    for (final contoh in [
      'sl<FirebaseAuth>().signOut()',
      '_firebaseAuth.signOut()',
      'FirebaseAuth.instance\n        .signOut()',
      'final f = auth.signOut;',
    ]) {
      expect(contoh, matches(_polaSignOut), reason: contoh);
    }
    expect('required this.signOut,'.contains(_polaSignOut), isFalse);
  });

  test('SignOutRequested hanya dibuat di logout_pending_guard.dart dan '
      'lock_screen.dart', () {
    expect(pemakai(RegExp(r'\bSignOutRequested\s*\(')).toSet(), {
      'auth_event.dart', // deklarasinya
      'logout_pending_guard.dart',
      'lock_screen.dart',
    });
  });
}
