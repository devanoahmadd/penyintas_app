import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

/// Dokumen yang gagal dibaca dilewati dan dicatat, supaya satu yang rusak tidak
/// menggagalkan seluruh daftarnya.
///
/// Catatannya hanya [label] dan tipe galat; pesan galat dan isi dokumen tidak
/// pernah ikut. [logIds] `false` untuk koleksi yang ID-nya berasal dari ketikan
/// pengguna.
List<T> parseDocs<T>(
  Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  T Function(String id, Map<String, dynamic> data) parse, {
  required String label,
  required bool logIds,
  void Function(Object error, StackTrace stack)? recordError,
}) {
  final hasil = <T>[];
  for (final d in docs) {
    try {
      hasil.add(parse(d.id, d.data()));
    } catch (e, s) {
      (recordError ?? _keCrashlytics)(
        StateError(
          'dokumen $label${logIds ? '/${d.id}' : ''} dilewati: '
          '${e.runtimeType}',
        ),
        s,
      );
    }
  }
  return hasil;
}

void _keCrashlytics(Object e, StackTrace s) {
  try {
    FirebaseCrashlytics.instance.recordError(e, s);
  } catch (_) {}
}
