import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/config/firestore_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  test('sesudah useFirestoreEmulator → persistenceEnabled false, host dan '
      'sslEnabled tetap', () async {
    await Firebase.initializeApp();
    final firestore = FirebaseFirestore.instance
      ..useFirestoreEmulator('10.0.2.2', 8080, automaticHostMapping: false);

    matikanCacheFirestore(firestore);

    expect(firestore.settings.persistenceEnabled, isFalse);
    expect(firestore.settings.host, '10.0.2.2:8080');
    expect(firestore.settings.sslEnabled, isFalse);
  });

  // Dipanggil sesudah Firestore dipakai = ditolak plugin.
  test('main.dart memanggil matikanCacheFirestore sesudah host lokal, sebelum '
      'di.init', () {
    final isi = File('lib/main.dart').readAsStringSync();
    final lokal = isi.indexOf('await sambungkanFirebaseLokal(');
    final cache = isi.indexOf('matikanCacheFirestore(');
    final pasang = isi.indexOf('await di.init(');
    expect(lokal, isNonNegative);
    expect(cache, greaterThan(lokal));
    expect(pasang, greaterThan(cache));
  });
}
