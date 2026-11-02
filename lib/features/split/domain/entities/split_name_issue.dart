import 'package:equatable/equatable.dart';

/// N6 — dua pesan berbeda: sama dengan namamu (displayName / "Aku" / "Me")
/// vs sama dengan teman lain.
enum SplitNameIssueKind { sameAsYou, duplicate }

class SplitNameIssue extends Equatable {
  const SplitNameIssue(this.participantId, this.kind);
  final String participantId;
  final SplitNameIssueKind kind;

  @override
  List<Object?> get props => [participantId, kind];
}
