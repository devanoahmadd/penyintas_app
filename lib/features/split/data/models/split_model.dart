import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/services/split_day_key.dart';

/// Baris split ↔ Drift ↔ Firestore. Payload disimpan APA ADANYA (teks JSON)
/// — di-decode hanya di detail/edit/saran nama/evaluasi ulang (R1).
class SplitModel extends Equatable {
  const SplitModel({
    required this.id,
    required this.title,
    required this.dayKey,
    required this.mode,
    required this.total,
    required this.myShare,
    required this.paidByMe,
    required this.payloadJson,
    required this.payloadState,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final int dayKey;
  final SplitMode mode;
  final int total;
  final int myShare;
  final bool paidByMe;
  final String payloadJson;
  final SplitPayloadState payloadState;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SplitModel.fromRow(Split row) => SplitModel(
    id: row.id,
    title: row.title,
    dayKey: row.dayKey,
    // Kolom `mode` asing tak pernah masuk (restore menyaringnya, K5e);
    // fallback ini hanya jaring agar baris tak pernah melempar.
    mode: SplitMode.fromWire(row.mode) ?? SplitMode.equal,
    total: row.total,
    myShare: row.myShare,
    paidByMe: row.paidByMe,
    payloadJson: row.payload,
    payloadState: SplitPayloadState.fromCode(row.payloadState),
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );

  /// Snapshot Urungkan (S-D7) — payload tetap TEKS apa adanya.
  SplitRowData toRowData() => SplitRowData(
    id: id,
    title: title,
    dayKey: dayKey,
    mode: mode,
    total: total,
    myShare: myShare,
    paidByMe: paidByMe,
    payloadJson: payloadJson,
    payloadState: payloadState,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  factory SplitModel.fromRowData(SplitRowData d) => SplitModel(
    id: d.id,
    title: d.title,
    dayKey: d.dayKey,
    mode: d.mode,
    total: d.total,
    myShare: d.myShare,
    paidByMe: d.paidByMe,
    payloadJson: d.payloadJson,
    payloadState: d.payloadState,
    createdAt: d.createdAt,
    updatedAt: d.updatedAt,
  );

  SplitsCompanion toCompanion() => SplitsCompanion.insert(
    id: id,
    title: title,
    dayKey: dayKey,
    mode: mode.wire,
    total: total,
    myShare: myShare,
    paidByMe: paidByMe,
    payload: payloadJson,
    payloadState: Value(payloadState.code),
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  SplitColumns get columns => SplitColumns(
    mode: mode.wire,
    paidByMe: paidByMe,
    total: total,
    myShare: myShare,
  );

  /// JSON rusak → corrupt, tak pernah melempar.
  SplitDecodeResult decodePayload() {
    final Object? raw;
    try {
      raw = jsonDecode(payloadJson);
    } on FormatException {
      return const SplitDecodeCorrupt('json');
    }
    return SplitPayloadCodec.decode(raw, columns: columns);
  }

  /// [payloadState] menimpa status KOLOM. Dipakai `watchSplit` untuk baris
  /// berkolom `ok` yang kini gagal decode, supaya header yang dibawa
  /// `SplitUnopenable` jujur (corrupt | newerVersion), tidak pernah `ok`.
  /// Null = pakai nilai kolom (riwayat tetap begitu, R1: tanpa decode).
  SplitHeader toHeader({
    required bool isRecorded,
    SplitPayloadState? payloadState,
  }) => SplitHeader(
    id: id,
    title: title,
    dayKey: dayKey,
    mode: mode,
    total: total,
    myShare: myShare,
    paidByMe: paidByMe,
    payloadState: payloadState ?? this.payloadState,
    isRecorded: isRecorded,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  /// §6.5 — payload sebagai MAP asli (bukan string), waktu epoch ms UTC
  /// dari NILAI KOLOM (bukan waktu push, pelajaran D23). `payloadState`
  /// lokal saja (R1). `serverUpdatedAt` TIDAK ditulis di sini — disisipkan
  /// `SyncDispatcher` (V5).
  Map<String, dynamic> toFirestore() => {
    'id': id,
    'title': title,
    'dayKey': dayKey,
    'mode': mode.wire,
    'total': total,
    'myShare': myShare,
    'paidByMe': paidByMe,
    'payload': jsonDecode(payloadJson) as Map<String, dynamic>,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  /// K5e — null bila tipe KOLOM salah atau `dayKey` bukan tanggal sah (V20)
  /// (dokumen dilewati restore, tanpa menggagalkan dokumen lain). Kolom sah
  /// tapi payload gagal codec → tetap model dengan `payloadState` 1/2 (E16).
  /// `serverUpdatedAt` (V5) bukan kolom — diabaikan di sini, dibaca restore
  /// lewat `SplitRemoteDoc`.
  static SplitModel? fromFirestore(String docId, Map<String, dynamic> d) {
    final mode = SplitMode.fromWire(d['mode']);
    final title = d['title'];
    final dayKey = d['dayKey'];
    final total = d['total'];
    final myShare = d['myShare'];
    final paidByMe = d['paidByMe'];
    final payload = d['payload'];
    final createdAt = d['createdAt'];
    final updatedAt = d['updatedAt'];
    if (d['id'] != docId ||
        mode == null ||
        title is! String ||
        dayKey is! int ||
        !isValidSplitDayKey(dayKey) || // V20 — 20260231 tak pernah masuk
        total is! int ||
        myShare is! int ||
        paidByMe is! bool ||
        payload is! Map ||
        createdAt is! int ||
        updatedAt is! int) {
      return null;
    }
    final kolom = SplitColumns(
      mode: mode.wire,
      paidByMe: paidByMe,
      total: total,
      myShare: myShare,
    );
    return SplitModel(
      id: docId,
      title: title,
      dayKey: dayKey,
      mode: mode,
      total: total,
      myShare: myShare,
      paidByMe: paidByMe,
      payloadJson: jsonEncode(payload),
      payloadState: SplitPayloadCodec.decode(payload, columns: kolom).state,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        createdAt,
        isUtc: true,
      ).toLocal(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        updatedAt,
        isUtc: true,
      ).toLocal(),
    );
  }

  @override
  List<Object?> get props => [
    id,
    title,
    dayKey,
    mode,
    total,
    myShare,
    paidByMe,
    payloadJson,
    payloadState,
    createdAt,
    updatedAt,
  ];
}
