import 'dart:convert';

import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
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

/// Contoh Per item §5.1 — Warung Bu Tini, 24 Sep 2026, PPN 11% + service 5%:
/// total 97.902; Raka 50.116, Sinta 12.820, Devano (Aku, pembayar) 34.966.
SplitRecord splitPerItemContoh() {
  const orang = [
    SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
    SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
    SplitParticipant(id: 'p3', name: 'Sinta', isMe: false, sharing: true),
  ];
  return SplitRecord(
    header: SplitHeader(
      id: 's1',
      title: 'Warung Bu Tini',
      dayKey: 20260924,
      mode: SplitMode.itemized,
      total: 97902,
      myShare: 34966,
      paidByMe: true,
      payloadState: SplitPayloadState.ok,
      isRecorded: false,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
    ),
    payload: const SplitPayload(
      draft: SplitDraft(
        mode: SplitMode.itemized,
        participants: orang,
        payerId: 'p1',
        items: [
          SplitItem(
            id: 'i1',
            name: 'ayam bakar',
            amount: 40000,
            assignees: ['p2'],
          ),
          SplitItem(
            id: 'i2',
            name: 'nasi goreng',
            amount: 27000,
            assignees: ['p1'],
          ),
          SplitItem(
            id: 'i3',
            name: 'es teh',
            amount: 9000,
            assignees: ['p1', 'p2', 'p3'],
          ),
          SplitItem(id: 'i4', name: 'kerupuk', amount: 8000, assignees: ['p3']),
        ],
        taxBp: 1100,
        serviceBp: 500,
      ),
      result: SplitSnapshot(
        cv: 1,
        grandTotal: 97902,
        shares: {'p1': 34966, 'p2': 50116, 'p3': 12820},
        meName: 'Devano',
      ),
    ),
  );
}
