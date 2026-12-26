import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

abstract class ReportRemoteDatasource {
  Future<(List<String>, String?)> getAiInsights({
    required Map<String, dynamic> reportData,
    required Map<String, dynamic> settingsData,
  });
}

class ReportRemoteDatasourceImpl implements ReportRemoteDatasource {
  const ReportRemoteDatasourceImpl({
    required FirebaseFunctions functions,
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    this.cacheTimeout = const Duration(seconds: 3),
  }) : _functions = functions,
       _firestore = firestore,
       _auth = auth;

  /// Batas membaca Insight tersimpan sebelum meminta yang baru.
  final Duration cacheTimeout;

  final FirebaseFunctions _functions;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<(List<String>, String?)> getAiInsights({
    required Map<String, dynamic> reportData,
    required Map<String, dynamic> settingsData,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('User tidak login.');

    final month = reportData['month'] as String;
    final tersimpan = await _tersimpan('users/$uid/insights/$month');
    if (tersimpan != null) return tersimpan;

    final callable = _functions.httpsCallable('generateInsight');
    final result = await callable.call({
      'transactions': reportData,
      'budgetSettings': settingsData,
    });
    final insights = (result.data['insights'] as List).cast<String>();
    final savingTip = result.data['savingTip'] as String?;

    // Tidak disimpan dari sini: rules melarang klien menulis `insights/`, dan
    // `generateInsight` sudah menyimpannya.
    return (insights, savingTip);
  }

  /// Insight berumur kurang dari 24 jam. `null` bila tidak ada, basi, atau
  /// tidak terbaca — tak satu pun menghalangi permintaan ke server.
  Future<(List<String>, String?)?> _tersimpan(String path) async {
    try {
      final cached = await _firestore.doc(path).get().timeout(cacheTimeout);
      final data = cached.data();
      if (data == null) return null;
      final cachedAt =
          (data['cachedAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
      if (DateTime.now().difference(cachedAt).inHours >= 24) return null;
      return (
        (data['insights'] as List).cast<String>(),
        data['savingTip'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}
