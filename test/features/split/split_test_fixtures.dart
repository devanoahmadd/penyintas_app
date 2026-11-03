import 'dart:convert';

import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';

/// Split Rata 3 orang, Aku pembayar & penanggung — valid menurut codec.
SplitModel splitRata({
  String id = 's1',
  String title = 'Warung',
  int dayKey = 20260924,
  int total = 90000,
  DateTime? createdAt,
  DateTime? updatedAt,
  List<String> teman = const ['Raka', 'Sinta'],
}) {
  final orang = [
    const SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
    for (var i = 0; i < teman.length; i++)
      SplitParticipant(
        id: 'p${i + 2}',
        name: teman[i],
        isMe: false,
        sharing: true,
      ),
  ];
  final n = orang.length;
  final dasar = total ~/ n;
  final shares = {for (final p in orang) p.id: dasar};
  shares['p1'] = shares['p1']! + total - dasar * n;
  final payload = SplitPayload(
    draft: SplitDraft(
      mode: SplitMode.equal,
      participants: orang,
      payerId: 'p1',
      equalTotal: total,
    ),
    result: SplitSnapshot(
      cv: 1,
      grandTotal: total,
      shares: shares,
      meName: 'Devano',
    ),
  );
  final t = createdAt ?? DateTime(2026, 9, 24, 12);
  return SplitModel(
    id: id,
    title: title,
    dayKey: dayKey,
    mode: SplitMode.equal,
    total: total,
    myShare: shares['p1']!,
    paidByMe: true,
    payloadJson: jsonEncode(SplitPayloadCodec.encode(payload)),
    payloadState: SplitPayloadState.ok,
    createdAt: t,
    updatedAt: updatedAt ?? t,
  );
}
