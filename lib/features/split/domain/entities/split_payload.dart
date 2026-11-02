import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Payload v1 (§6.3) = draft + snapshot + versi + mata uang.
class SplitPayload extends Equatable {
  const SplitPayload({
    required this.draft,
    required this.result,
    this.v = kSplitPayloadVersion,
    this.currency = kSplitCurrency,
  });

  final SplitDraft draft;
  final SplitSnapshot result;
  final int v;
  final String currency;

  @override
  List<Object?> get props => [draft, result, v, currency];
}
