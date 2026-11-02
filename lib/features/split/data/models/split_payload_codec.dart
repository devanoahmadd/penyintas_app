import 'package:flutter/foundation.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Kolom baris yang ikut divalidasi terhadap payload (L4 + invarian snapshot).
class SplitColumns {
  const SplitColumns({
    required this.mode,
    required this.paidByMe,
    required this.total,
    required this.myShare,
  });
  final String mode;
  final bool paidByMe;
  final int total;
  final int myShare;
}

sealed class SplitDecodeResult {
  const SplitDecodeResult();
  SplitPayloadState get state;
}

final class SplitDecodeOk extends SplitDecodeResult {
  const SplitDecodeOk(this.payload);
  final SplitPayload payload;
  @override
  SplitPayloadState get state => SplitPayloadState.ok;
}

final class SplitDecodeNewer extends SplitDecodeResult {
  const SplitDecodeNewer();
  @override
  SplitPayloadState get state => SplitPayloadState.newerVersion;
}

final class SplitDecodeCorrupt extends SplitDecodeResult {
  const SplitDecodeCorrupt(this.reason);

  /// Untuk log Crashlytics — TANPA isi payload/nama (§7.2).
  final String reason;
  @override
  SplitPayloadState get state => SplitPayloadState.corrupt;
}

class _Rusak implements Exception {
  const _Rusak(this.alasan);
  final String alasan;
}

/// Codec payload v1 (§6.3). Data cloud bisa rusak/dimanipulasi dan rules tak
/// bisa loop, jadi seluruh validasi struktural tinggal di sini. Tak pernah
/// melempar ke pemanggil.
abstract final class SplitPayloadCodec {
  /// R1 — Riwayat, badge, ringkasan TIDAK BOLEH decode. Test menghitung ini.
  @visibleForTesting
  static int debugDecodeCount = 0;

  static Map<String, dynamic> encode(SplitPayload p) {
    final d = p.draft;
    final r = p.result;
    return {
      'v': p.v,
      'currency': p.currency,
      'payerId': d.payerId,
      'participants': [
        for (final x in d.participants)
          {'id': x.id, 'name': x.name, 'isMe': x.isMe, 'sharing': x.sharing},
      ],
      'items': [
        for (final i in d.items)
          {
            'id': i.id,
            'name': i.name,
            'amount': i.amount,
            'assignees': [...i.assignees],
          },
      ],
      // Kunci nullable SELALU ditulis — rules `payload.totalOverride == null`
      // menilai kunci yang tak ada sebagai galat (= tolak).
      'equalTotal': d.equalTotal,
      'taxBp': d.taxBp,
      'serviceBp': d.serviceBp,
      'discount': d.discount,
      'totalOverride': d.totalOverride,
      'result': {
        'cv': r.cv,
        'grandTotal': r.grandTotal,
        'shares': {...r.shares},
        'meName': r.meName,
      },
    };
  }

  static SplitDecodeResult decode(
    Object? raw, {
    required SplitColumns columns,
  }) {
    debugDecodeCount++;
    try {
      return _decode(raw, columns);
    } on _Rusak catch (e) {
      return SplitDecodeCorrupt(e.alasan);
    } on TypeError {
      return const SplitDecodeCorrupt('tipe');
    }
  }

  static SplitDecodeResult _decode(Object? raw, SplitColumns c) {
    final m = _map(raw, 'payload');
    final v = m['v'];
    if (v is! int || v < 1) throw const _Rusak('v');
    if (v > kSplitPayloadVersion) return const SplitDecodeNewer();
    final currency = m['currency'];
    if (currency is! String) throw const _Rusak('currency');
    if (currency != kSplitCurrency) return const SplitDecodeNewer();

    final mode =
        SplitMode.fromWire(c.mode) ?? (throw const _Rusak('kolom mode'));
    final draft = SplitDraft(
      mode: mode,
      participants: [
        for (final e in _list(m['participants'], 'participants'))
          _participant(e),
      ],
      payerId: _str(m['payerId'], 'payerId'),
      items: [for (final e in _list(m['items'], 'items')) _item(e)],
      equalTotal: _intOrNull(m, 'equalTotal'),
      taxBp: _int(m['taxBp'], 'taxBp'),
      serviceBp: _int(m['serviceBp'], 'serviceBp'),
      discount: _int(m['discount'], 'discount'),
      totalOverride: _intOrNull(m, 'totalOverride'),
    );
    final r = _map(m['result'], 'result');
    final sharesRaw = _map(r['shares'], 'shares');
    final snapshot = SplitSnapshot(
      cv: _int(r['cv'], 'cv'),
      grandTotal: _int(r['grandTotal'], 'grandTotal'),
      shares: {
        for (final e in sharesRaw.entries) e.key: _int(e.value, 'share'),
      },
      meName: _strOrNull(r, 'meName'),
    );
    _validate(draft, snapshot, c);
    return SplitDecodeOk(SplitPayload(draft: draft, result: snapshot));
  }

  static void _validate(SplitDraft d, SplitSnapshot s, SplitColumns c) {
    final ps = d.participants;
    if (ps.length < kSplitMinPeople || ps.length > kSplitMaxPeople) {
      throw const _Rusak('jumlah peserta');
    }
    if (d.items.length > kSplitMaxItems) throw const _Rusak('jumlah item');
    if (ps.any((p) => p.id.isEmpty) ||
        ps.map((p) => p.id).toSet().length != ps.length) {
      throw const _Rusak('id peserta');
    }
    if (d.items.any((i) => i.id.isEmpty) ||
        d.items.map((i) => i.id).toSet().length != d.items.length) {
      throw const _Rusak('id item');
    }
    final mes = ps.where((p) => p.isMe).toList();
    if (mes.length != 1) throw const _Rusak('isMe');
    final me = mes.single;
    if (me.name != '') throw const _Rusak('nama isMe'); // C5
    for (final p in ps) {
      if (p.isMe) continue;
      // V7 — wajib bersih (cleanText) & bebas karakter terlarang (fitsParticipantName).
      if (p.name.isEmpty ||
          p.name != cleanText(p.name) ||
          !fitsParticipantName(p.name)) {
        throw const _Rusak('nama teman');
      }
      if (!p.sharing) throw const _Rusak('teman tak menanggung');
    }
    final meName = s.meName;
    if (meName != null) {
      if (meName.trim().isEmpty || !fitsMeName(meName)) {
        throw const _Rusak('meName');
      }
      final k = nameKey(meName);
      if (ps.any((p) => !p.isMe && nameKey(p.name) == k)) {
        throw const _Rusak('meName = nama teman');
      }
    }
    final payer =
        ps.where((p) => p.id == d.payerId).firstOrNull ??
        (throw const _Rusak('payerId'));
    if (c.paidByMe != payer.isMe) throw const _Rusak('paidByMe'); // L4
    final penanggung = {
      for (final p in ps)
        if (p.sharing) p.id,
    };
    if (penanggung.isEmpty) throw const _Rusak('tanpa penanggung');
    if (d.taxBp < 0 ||
        d.taxBp > kSplitBpMax ||
        d.serviceBp < 0 ||
        d.serviceBp > kSplitBpMax) {
      throw const _Rusak('bp'); // P13 — SELALU, sama dengan rules
    }
    if (d.discount < 0) throw const _Rusak('diskon negatif');

    if (d.mode == SplitMode.equal) {
      if (d.equalTotal == null || d.items.isNotEmpty) {
        throw const _Rusak('mode ↔ bentuk'); // L4
      }
      if (d.taxBp != 0 ||
          d.serviceBp != 0 ||
          d.discount != 0 ||
          d.totalOverride != null) {
        throw const _Rusak('Rata berisi helper'); // S-B3
      }
      if (s.grandTotal != d.equalTotal) {
        throw const _Rusak('grandTotal ≠ equalTotal');
      }
    } else {
      if (d.equalTotal != null || d.items.isEmpty) {
        throw const _Rusak('mode ↔ bentuk'); // L4
      }
      var subtotal = 0;
      for (final it in d.items) {
        if (it.name.isEmpty ||
            it.name != cleanText(it.name) ||
            !fitsItemName(it.name)) {
          throw const _Rusak('nama item'); // P17 + V7
        }
        if (it.amount < kSplitItemAmountMin ||
            it.amount > kSplitItemAmountMax) {
          throw const _Rusak('nominal item');
        }
        if (it.assignees.isEmpty ||
            it.assignees.toSet().length != it.assignees.length ||
            !penanggung.containsAll(it.assignees)) {
          throw const _Rusak('assignees');
        }
        subtotal += it.amount;
      }
      if (subtotal > kSplitSubtotalMax) throw const _Rusak('subtotal');
      for (final id in penanggung) {
        if (!d.items.any((it) => it.assignees.contains(id))) {
          throw const _Rusak('penanggung tanpa item'); // L1
        }
      }
      final override = d.totalOverride;
      if (override == null) {
        if (d.discount > 0 &&
            d.discount >=
                subtotal + SplitCalculator.serviceOf(subtotal, d.serviceBp)) {
          throw const _Rusak('diskon');
        }
      } else {
        if (override < 1 || override > kSplitGrandTotalMax) {
          throw const _Rusak('override');
        }
        if (s.grandTotal != override) {
          throw const _Rusak('grandTotal ≠ override');
        }
      }
    }

    if (s.cv < 1) throw const _Rusak('cv');
    if (s.grandTotal < 1 || s.grandTotal > kSplitGrandTotalMax) {
      throw const _Rusak('grandTotal');
    }
    if (s.grandTotal < penanggung.length) {
      throw const _Rusak('total < penanggung'); // L3
    }
    // Invarian snapshot (S-B6).
    if (s.shares.length != penanggung.length ||
        !penanggung.containsAll(s.shares.keys)) {
      throw const _Rusak('kunci shares');
    }
    if (s.shares.values.any((x) => x < 0)) throw const _Rusak('share negatif');
    // Batas atas per bagian: ≤ 20 entri × 1e9 tak mungkin membungkus int64,
    // jadi Σ di bawah tak bisa "kebetulan" sama dengan grandTotal.
    if (s.shares.values.any((x) => x > kSplitGrandTotalMax)) {
      throw const _Rusak('share melebihi batas');
    }
    if (s.shares.values.fold(0, (a, b) => a + b) != s.grandTotal) {
      throw const _Rusak('Σ shares');
    }
    if (s.grandTotal != c.total) throw const _Rusak('kolom total');
    if ((s.shares[me.id] ?? 0) != c.myShare) {
      throw const _Rusak('kolom myShare');
    }
  }

  // ── Pembaca bertipe ketat (Firestore & jsonDecode sama-sama memberi int) ──
  static Map<String, dynamic> _map(Object? v, String f) =>
      v is Map ? v.cast<String, dynamic>() : throw _Rusak('$f bukan map');
  static List<Object?> _list(Object? v, String f) =>
      v is List ? v.cast<Object?>() : throw _Rusak('$f bukan list');
  static int _int(Object? v, String f) =>
      v is int ? v : throw _Rusak('$f bukan int');
  static String _str(Object? v, String f) =>
      v is String ? v : throw _Rusak('$f bukan string');
  static bool _bool(Object? v, String f) =>
      v is bool ? v : throw _Rusak('$f bukan bool');

  static int? _intOrNull(Map<String, dynamic> m, String k) {
    if (!m.containsKey(k)) throw _Rusak('$k hilang');
    final v = m[k];
    return v == null ? null : _int(v, k);
  }

  static String? _strOrNull(Map<String, dynamic> m, String k) {
    if (!m.containsKey(k)) throw _Rusak('$k hilang');
    final v = m[k];
    return v == null ? null : _str(v, k);
  }

  static SplitParticipant _participant(Object? raw) {
    final m = _map(raw, 'participant');
    return SplitParticipant(
      id: _str(m['id'], 'participant.id'),
      name: _str(m['name'], 'participant.name'),
      isMe: _bool(m['isMe'], 'participant.isMe'),
      sharing: _bool(m['sharing'], 'participant.sharing'),
    );
  }

  static SplitItem _item(Object? raw) {
    final m = _map(raw, 'item');
    return SplitItem(
      id: _str(m['id'], 'item.id'),
      name: _str(m['name'], 'item.name'),
      amount: _int(m['amount'], 'item.amount'),
      assignees: [
        for (final a in _list(m['assignees'], 'item.assignees'))
          _str(a, 'assignee'),
      ],
    );
  }
}
