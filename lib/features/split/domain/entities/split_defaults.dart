import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';

/// S-C7 — diturunkan dari data, tanpa state baru (otomatis tersapu saat logout).
class SplitDefaults extends Equatable {
  const SplitDefaults({required this.mode, required this.category});

  /// Mode split ber-`createdAt` terbaru; belum ada split → Rata.
  final SplitMode mode;

  /// Rantai fallback E25. Null HANYA bila tak ada kategori expense sama sekali.
  final String? category;

  @override
  List<Object?> get props => [mode, category];
}
