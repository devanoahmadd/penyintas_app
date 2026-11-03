import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

void main() {
  test(
    'T2.11 · SplitPayloadState: kode 0/1/2, kode asing = corrupt (tak melempar)',
    () {
      expect(SplitPayloadState.fromCode(0), SplitPayloadState.ok);
      expect(SplitPayloadState.fromCode(1), SplitPayloadState.newerVersion);
      expect(SplitPayloadState.fromCode(2), SplitPayloadState.corrupt);
      expect(SplitPayloadState.fromCode(9), SplitPayloadState.corrupt);
      for (final s in SplitPayloadState.values) {
        expect(SplitPayloadState.fromCode(s.code), s);
      }
    },
  );

  test('T2.12 · SplitMode.fromWire', () {
    expect(SplitMode.fromWire('equal'), SplitMode.equal);
    expect(SplitMode.fromWire('itemized'), SplitMode.itemized);
    expect(SplitMode.fromWire('Equal'), isNull);
    expect(SplitMode.fromWire(1), isNull);
    expect(SplitMode.equal.wire, 'equal');
  });

  test('T2.13 · urutan SplitInvalidReason = urutan prioritas R6', () {
    expect(SplitInvalidReason.values, const [
      SplitInvalidReason.tooFewPeople,
      SplitInvalidReason.noSharer,
      SplitInvalidReason.duplicateName,
      SplitInvalidReason.emptyItems,
      SplitInvalidReason.unassignedItem,
      SplitInvalidReason.sharerWithoutItem,
      SplitInvalidReason.itemAmountOutOfRange,
      SplitInvalidReason.taxOutOfRange,
      SplitInvalidReason.serviceOutOfRange,
      SplitInvalidReason.discountTooLarge,
      SplitInvalidReason.subtotalTooLarge,
      SplitInvalidReason.totalNotPositive,
      SplitInvalidReason.totalBelowSharers,
      SplitInvalidReason.totalTooLarge,
    ]);
  });

  test(
    'T2.14 · SplitDraft.copyWith: sentinel membedakan "tak diubah" dari null',
    () {
      const d = SplitDraft(
        mode: SplitMode.itemized,
        participants: [
          SplitParticipant(id: 'p1', name: '', isMe: true, sharing: false),
          SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
        ],
        payerId: 'p1',
        totalOverride: 97440,
      );
      expect(d.copyWith().totalOverride, 97440);
      expect(d.copyWith(totalOverride: null).totalOverride, isNull);
      expect(d.me.id, 'p1');
      expect(d.sharers.map((p) => p.id), ['p2']);
    },
  );

  test(
    'T2.20 · SplitDraft.copyWith: sentinel equalTotal — copyWith() mempertahankan, null mengosongkan, dua sentinel tak saling bocor',
    () {
      const d = SplitDraft(
        mode: SplitMode.equal,
        participants: [
          SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
          SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
        ],
        payerId: 'p1',
        equalTotal: 90000,
        totalOverride: 97440,
      );
      // Tanpa argumen → nilai lama bertahan.
      expect(d.copyWith().equalTotal, 90000);
      // null EKSPLISIT → dikosongkan (bukan dianggap "tak diubah").
      expect(d.copyWith(equalTotal: null).equalTotal, isNull);
      // Nilai baru → menimpa.
      expect(d.copyWith(equalTotal: 120000).equalTotal, 120000);
      // Mengosongkan satu sentinel tak menyentuh sentinel lain.
      expect(d.copyWith(equalTotal: null).totalOverride, 97440);
      expect(d.copyWith(totalOverride: null).equalTotal, 90000);
      // Dan tak menyentuh bidang lain.
      expect(d.copyWith(equalTotal: null).payerId, 'p1');
      expect(d.copyWith(equalTotal: null).participants, d.participants);
    },
  );
}
