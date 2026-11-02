import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';

/// Hasil memuat satu split untuk detail/edit.
sealed class SplitLoad extends Equatable {
  const SplitLoad();
}

final class SplitLoaded extends SplitLoad {
  const SplitLoaded(this.record);
  final SplitRecord record;

  @override
  List<Object?> get props => [record];
}

/// S-D5 — `header.payloadState` = newerVersion | corrupt. Hanya Hapus.
final class SplitUnopenable extends SplitLoad {
  const SplitUnopenable(this.header);
  final SplitHeader header;

  @override
  List<Object?> get props => [header];
}

/// E13 — baris tidak ada (terhapus, id asing).
final class SplitMissing extends SplitLoad {
  const SplitMissing();

  @override
  List<Object?> get props => const [];
}
