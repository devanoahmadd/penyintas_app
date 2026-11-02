import 'package:equatable/equatable.dart';

/// Item mode Per item. [assignees] = id penanggung item ini (⊆ penanggung).
class SplitItem extends Equatable {
  const SplitItem({
    required this.id,
    required this.name,
    required this.amount,
    required this.assignees,
  });

  final String id;
  final String name;
  final int amount;
  final List<String> assignees;

  SplitItem copyWith({String? name, int? amount, List<String>? assignees}) =>
      SplitItem(
        id: id,
        name: name ?? this.name,
        amount: amount ?? this.amount,
        assignees: assignees ?? this.assignees,
      );

  @override
  List<Object?> get props => [id, name, amount, assignees];
}
