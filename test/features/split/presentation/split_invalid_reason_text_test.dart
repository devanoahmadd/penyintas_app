import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_invalid_reason_text.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_fees_block.dart';

import 'split_test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;
  setUpAll(() async => l10n = await muatL10n());

  test(
    'T21.3 · baris status: alasan pertama + "· +n lagi"; nama penanggung tanpa item; "Aku" untuk isMe',
    () {
      const orang = [
        SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
        SplitParticipant(id: 'p1', name: 'Raka', isMe: false, sharing: true),
      ];
      final r = SplitCalculator.compute(
        const SplitDraft(
          mode: SplitMode.itemized,
          participants: orang,
          payerId: 'p0',
          items: [
            SplitItem(id: 'i0', name: 'x', amount: 1000, assignees: ['p1']),
          ],
          taxBp: 5000,
        ),
      );
      expect(
        splitInvalidStatusLine(result: r, participants: orang, l10n: l10n),
        '${l10n.splitInvalidSharerWithoutItem(l10n.splitMe)} · ${l10n.splitInvalidMore(1)}',
      );
    },
  );

  test(
    'T21.23 · V25: pesan batas memakai nilai konstanta lewat formatRupiah',
    () {
      const orang = [
        SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
        SplitParticipant(id: 'p1', name: 'Raka', isMe: false, sharing: true),
      ];
      final r = SplitCalculator.compute(
        const SplitDraft(
          mode: SplitMode.itemized,
          participants: orang,
          payerId: 'p0',
          items: [
            SplitItem(id: 'i0', name: 'x', amount: 0, assignees: ['p0']),
            SplitItem(id: 'i1', name: 'y', amount: 1000, assignees: ['p1']),
          ],
        ),
      );
      expect(
        splitInvalidStatusLine(result: r, participants: orang, l10n: l10n),
        startsWith(l10n.splitInvalidItemAmount('Rp 1', 'Rp 100.000.000')),
      );
    },
  );

  test('T21.4 · parsePercentToBp: koma & titik, maks 2 desimal', () {
    expect(parsePercentToBp(''), 0);
    expect(parsePercentToBp('11'), 1100);
    expect(parsePercentToBp('11,5'), 1150);
    expect(parsePercentToBp('11.25'), 1125);
    expect(parsePercentToBp('0,05'), 5);
    expect(parsePercentToBp('11,555'), isNull);
    expect(parsePercentToBp('abc'), isNull);
  });
}
