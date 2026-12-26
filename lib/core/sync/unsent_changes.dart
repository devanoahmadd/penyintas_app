import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';

/// Satu sumber data yang bisa punya perubahan belum terkirim.
abstract interface class UnsentSource {
  /// `true` = [prepare] sendiri yang mengirim, bukan mengantrekan.
  bool get sendsDirectly;

  /// Antrekan atau kirim yang belum punya jalan ke cloud.
  Future<void> prepare();
  Future<bool> hasUnsent();
}

/// Sumber yang barisnya dikirim lewat antrean.
class QueuedUnsentSource implements UnsentSource {
  const QueuedUnsentSource({
    required AppDatabase db,
    required OutboxWriter outbox,
    required String collection,
    required Future<Map<String, Map<String, dynamic>>> Function() unsentDocs,
  }) : _db = db,
       _outbox = outbox,
       _collection = collection,
       _unsentDocs = unsentDocs;

  final AppDatabase _db;
  final OutboxWriter _outbox;

  /// Relatif terhadap `users/{uid}/`, mis. `transactions`.
  final String _collection;

  /// Id dokumen → isinya, untuk tiap baris yang belum bertanda terkirim.
  final Future<Map<String, Map<String, dynamic>>> Function() _unsentDocs;

  @override
  bool get sendsDirectly => false;

  @override
  Future<void> prepare() => _outbox.write((tx) async {
    final antre = await pendingDocIds(_db, 'users/${tx.uid}/$_collection');
    for (final e in (await _unsentDocs()).entries) {
      if (antre.contains(e.key)) continue;
      await tx.enqueue(
        path: '$_collection/${e.key}',
        operation: SyncOperation.create,
        data: e.value,
      );
    }
  }, onError: const CacheFailure());

  @override
  Future<bool> hasUnsent() async => (await _unsentDocs()).isNotEmpty;
}

/// Jawaban atas "apa yang hilang kalau pengguna keluar sekarang?", untuk
/// dialog logout.
class UnsentChanges {
  UnsentChanges({
    required SyncService sync,
    required List<UnsentSource> sources,
  }) : _sync = sync,
       _sources = sources;

  final SyncService _sync;
  final List<UnsentSource> _sources;

  /// Tanpa batas waktu sendiri; pemanggil yang membatasi tunggu. Antrean tidak
  /// menunggu sumber yang mengirim sendiri: yang satu bisa macet.
  Future<void> trySend() async {
    Future<void> siapkan({required bool langsung}) => Future.wait([
      for (final s in _sources)
        if (s.sendsDirectly == langsung) _aman(s),
    ]);
    await Future.wait([
      siapkan(langsung: false).then((_) => _sync.requestFlush(manual: true)),
      siapkan(langsung: true),
    ]);
  }

  /// Tidak bisa dipastikan → `true`: lebih baik peringatan yang berlebih
  /// daripada data yang hilang diam-diam.
  Future<bool> hasAny() async {
    try {
      if (await _sync.hasPendingItems()) return true;
      for (final s in _sources) {
        if (await s.hasUnsent()) return true;
      }
      return false;
    } catch (e, s) {
      _catat(e, s);
      return true;
    }
  }

  /// Satu sumber yang gagal tidak menahan yang lain.
  static Future<void> _aman(UnsentSource s) async {
    try {
      await s.prepare();
    } catch (e, stack) {
      _catat(e, stack);
    }
  }

  static void _catat(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(tanpaIsi(e), s);
    } catch (_) {}
  }
}
