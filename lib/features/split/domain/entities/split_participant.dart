import 'package:equatable/equatable.dart';

/// Peserta (R5). Tepat satu `isMe`; `name` milik isMe SELALU "" (labelnya
/// dirender dari l10n `splitMe`, C5). Hanya isMe yang boleh `sharing = false`.
class SplitParticipant extends Equatable {
  const SplitParticipant({
    required this.id,
    required this.name,
    required this.isMe,
    required this.sharing,
  });

  final String id;
  final String name;
  final bool isMe;

  /// "Ikut menanggung" — penanggung ≠ pembayar (S-B2).
  final bool sharing;

  SplitParticipant copyWith({String? name, bool? sharing}) => SplitParticipant(
    id: id,
    name: name ?? this.name,
    isMe: isMe,
    sharing: sharing ?? this.sharing,
  );

  @override
  List<Object?> get props => [id, name, isMe, sharing];
}
