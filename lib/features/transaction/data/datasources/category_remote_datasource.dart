import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:penyintas_app/core/sync/parse_docs.dart';
import 'package:penyintas_app/features/transaction/data/models/category_model.dart';

/// Hanya membaca; semua tulisan lewat antrean.
abstract class CategoryRemoteDatasource {
  /// Dijawab SERVER, bukan cache. Dokumen yang rusak dilewati; galat
  /// jaringan diteruskan ke pemanggil.
  Future<List<CategoryModel>> getCategories(String uid);
}

class CategoryRemoteDatasourceImpl implements CategoryRemoteDatasource {
  CategoryRemoteDatasourceImpl({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  @override
  Future<List<CategoryModel>> getCategories(String uid) async {
    final snap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('categories')
        .get(const GetOptions(source: Source.server));
    return parseDocs(
      snap.docs,
      CategoryModel.fromFirestore,
      label: 'categories',
      logIds: false, // slug berasal dari nama yang diketik pengguna
    );
  }
}
