import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';

class SplitSaveParams extends Equatable {
  const SplitSaveParams({
    required this.id,
    required this.title,
    required this.dayKey,
    required this.draft,
    this.deleteRecordIfZero = false,
  });

  final String id;
  final String title;
  final int dayKey;
  final SplitDraft draft;
  final bool deleteRecordIfZero;

  @override
  List<Object?> get props => [id, title, dayKey, draft, deleteRecordIfZero];
}

/// `displayName` TERKINI dibaca saat simpan (L6: edit me-refresh `meName`).
/// Gagal dibaca → null (label "Aku"/"Me"), bukan galat simpan.
Future<SplitSaveRequest> buildSplitSaveRequest(
  PreferencesRepository prefs,
  SplitSaveParams p,
) async {
  String? displayName;
  try {
    displayName = (await prefs.read()).displayName;
  } catch (_) {
    displayName = null;
  }
  return SplitSaveRequest(
    id: p.id,
    title: p.title,
    dayKey: p.dayKey,
    draft: p.draft,
    displayName: displayName,
    deleteRecordIfZero: p.deleteRecordIfZero,
  );
}
