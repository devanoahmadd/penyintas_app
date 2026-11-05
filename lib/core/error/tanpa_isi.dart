import 'package:firebase_core/firebase_core.dart';

/// §7.2 — saringan sebelum Crashlytics, yang memakai `toString()` sebagai
/// alasan. `SqliteException` memuat `parameters:` (judul, nama teman) dan
/// `FormatException` memuat cuplikan JSON antrean. `FirebaseException` tetap
/// utuh karena kodenya dibutuhkan untuk diagnosa.
Object tanpaIsi(Object e) => e is FirebaseException
    ? e
    : StateError('galat tanpa isi: ${e.runtimeType}');
