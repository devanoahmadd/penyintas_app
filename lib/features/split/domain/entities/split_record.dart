import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';

/// Split yang bisa dibuka (payloadState = ok) — detail, edit, share, PNG.
class SplitRecord extends Equatable {
  const SplitRecord({required this.header, required this.payload});
  final SplitHeader header;
  final SplitPayload payload;

  @override
  List<Object?> get props => [header, payload];
}
