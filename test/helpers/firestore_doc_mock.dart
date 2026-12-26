import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mocktail/mocktail.dart';

// Tiga kelas berikut ditandai `@sealed` oleh cloud_firestore. Tetap ditiru
// karena `fake_cloud_firestore` mengabaikan `GetOptions`, sehingga tidak bisa
// membuktikan bahwa sebuah bacaan memakai `Source.server`.

// ignore: subtype_of_sealed_class
class _Doc extends Mock implements DocumentReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Col extends Mock implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Snap extends Mock implements DocumentSnapshot<Map<String, dynamic>> {}

class _Firestore extends Mock implements FirebaseFirestore {}

/// Firestore tiruan berisi SATU dokumen.
class MockDocFirestore {
  MockDocFirestore._(this.firestore, this.doc);
  final FirebaseFirestore firestore;
  final DocumentReference<Map<String, dynamic>> doc;
}

/// Semua `collection()`/`doc()` berantai kembali ke dokumen yang sama.
MockDocFirestore dokumenTunggal(DocumentSnapshot<Map<String, dynamic>> snap) {
  registerFallbackValue(const GetOptions());
  final fs = _Firestore();
  final col = _Col();
  final doc = _Doc();
  when(() => fs.collection(any())).thenReturn(col);
  when(() => col.doc(any())).thenReturn(doc);
  when(() => doc.collection(any())).thenReturn(col);
  when(() => doc.get(any())).thenAnswer((_) async => snap);
  return MockDocFirestore._(fs, doc);
}

/// Snapshot dengan isi [data]; `null` berarti dokumennya tidak ada.
DocumentSnapshot<Map<String, dynamic>> cuplikan(Map<String, dynamic>? data) {
  final snap = _Snap();
  when(() => snap.exists).thenReturn(data != null);
  when(() => snap.data()).thenReturn(data);
  return snap;
}

// ignore: subtype_of_sealed_class
class _QuerySnap extends Mock implements QuerySnapshot<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _QueryDoc extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

/// Jawaban `collection.get()` berisi [docs] (ID → isi).
QuerySnapshot<Map<String, dynamic>> kumpulanDokumen(
  Map<String, Map<String, dynamic>> docs,
) {
  final snap = _QuerySnap();
  final isi = [
    for (final e in docs.entries)
      () {
        final d = _QueryDoc();
        when(() => d.id).thenReturn(e.key);
        when(() => d.data()).thenReturn(e.value);
        return d;
      }(),
  ];
  when(() => snap.docs).thenReturn(isi);
  return snap;
}

/// Firestore tiruan berisi SATU koleksi kosong; `where()` kembali ke koleksi
/// yang sama, jadi semua tarikan berakhir di [koleksi]`.get(...)`.
class MockKoleksiFirestore {
  MockKoleksiFirestore() {
    registerFallbackValue(const GetOptions());
    final doc = _Doc();
    final snap = _QuerySnap();
    when(() => snap.docs).thenReturn([]);
    when(() => firestore.collection(any())).thenReturn(koleksi);
    when(() => koleksi.doc(any())).thenReturn(doc);
    when(() => doc.collection(any())).thenReturn(koleksi);
    when(
      () => koleksi.where(
        any(),
        isGreaterThanOrEqualTo: any(named: 'isGreaterThanOrEqualTo'),
      ),
    ).thenReturn(koleksi);
    when(() => koleksi.get(any())).thenAnswer((_) async => snap);
    // Pemanggilan tanpa opsi: dibedakan supaya test merah menunjuk sebabnya.
    when(() => koleksi.get()).thenAnswer((_) async => snap);
  }

  final FirebaseFirestore firestore = _Firestore();
  final CollectionReference<Map<String, dynamic>> koleksi = _Col();
}
