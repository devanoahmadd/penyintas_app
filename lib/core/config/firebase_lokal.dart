import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Host Firebase lokal untuk uji, atau `null` bila app harus memakai Firebase
/// biasa. Build rilis selalu `null`, apa pun nilai opsinya.
///
/// Dipakai lewat `--dart-define=FIREBASE_LOKAL=10.0.2.2` pada build debug.
String? hostFirebaseLokal({required bool debug, required String nilai}) =>
    debug && nilai.isNotEmpty ? nilai : null;

/// Mengarahkan semua layanan Firebase yang bisa ditiru ke [host]. Wajib
/// dipanggil tepat sesudah `Firebase.initializeApp`, sebelum layanan mana pun
/// dipakai.
///
/// - Functions ikut diarahkan walau emulatornya tidak dijalankan, supaya tidak
///   ada panggilan uji yang sampai ke produksi.
/// - Host dipakai apa adanya (`automaticHostMapping: false`): `10.0.2.2` dan
///   `127.0.0.1` (lewat `adb reverse`) sama-sama bisa tanpa mengubah kode.
/// - Yang tetap menyentuh produksi: Remote Config (hanya baca) dan Messaging
///   (token perangkat). Keduanya tidak punya tiruan lokal dan diterima.
Future<void> sambungkanFirebaseLokal(String host) async {
  await FirebaseAuth.instance.useAuthEmulator(
    host,
    9099,
    automaticHostMapping: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(
    host,
    8080,
    automaticHostMapping: false,
  );
  await FirebaseStorage.instance.useStorageEmulator(
    host,
    9199,
    automaticHostMapping: false,
  );
  FirebaseFunctions.instanceFor(
    region: 'asia-southeast2',
  ).useFunctionsEmulator(host, 5001, automaticHostMapping: false);

  // Data uji tidak boleh ikut terkirim ke dasbor produksi.
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false);
  await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(false);
  await FirebasePerformance.instance.setPerformanceCollectionEnabled(false);
}
