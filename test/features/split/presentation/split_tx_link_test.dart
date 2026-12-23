import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_tx_link.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

import '../split_test_fixtures.dart';
import 'split_test_app.dart';

class _Watch extends Mock implements WatchSplit {}

SplitRecord _rekam({String title = 'Warung'}) {
  final m = splitRata(title: title);
  return SplitRecord(
    header: m.toHeader(isRecorded: true),
    payload: (m.decodePayload() as SplitDecodeOk).payload,
  );
}

final _tx = TransactionEntity(
  id: 'split_s1',
  amount: 30000,
  category: 'food',
  type: TransactionType.expense,
  date: DateTime(2026, 9, 24, 12),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
  sourceSplitId: 's1',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // muatL10n membaca aset
  late AppLocalizations l10n;
  late _Watch watch;
  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });
  setUp(() => watch = _Watch());

  Future<SplitTxLink> jalankan(TransactionEntity tx) => resolveSplitTxLink(
    tx: tx,
    watchSplit: watch,
    strings: L10nSplitShareStrings(l10n),
  );

  test(
    'T24.1 · Loaded → kunci E9 berjudul tampilan; judul kosong → judul default "Patungan 24 Sep"',
    () async {
      when(
        () => watch('s1'),
      ).thenAnswer((_) => Stream.value(Right(SplitLoaded(_rekam()))));
      expect((await jalankan(_tx)).lockTitle, 'Warung');
      when(
        () => watch('s1'),
      ).thenAnswer((_) => Stream.value(Right(SplitLoaded(_rekam(title: '')))));
      final l = await jalankan(_tx);
      expect([l.lockTitle, l.originUnopenable], ['Patungan 24 Sep', false]);
    },
  );

  test(
    'T24.2 · E11: Unopenable → tetap bisa diedit + keterangan (originUnopenable), tanpa kunci',
    () async {
      when(() => watch('s1')).thenAnswer(
        (_) => Stream.value(Right(SplitUnopenable(_rekam().header))),
      );
      final l = await jalankan(_tx);
      expect([l.lockTitle, l.originUnopenable], [null, true]);
    },
  );

  test(
    'T24.3 · Missing / galat → keduanya kosong; id dari prefix bila sourceSplitId null',
    () async {
      when(
        () => watch('s1'),
      ).thenAnswer((_) => Stream.value(const Right(SplitMissing())));
      var l = await jalankan(_tx);
      expect([l.lockTitle, l.originUnopenable], [null, false]);
      when(
        () => watch('s1'),
      ).thenAnswer((_) => Stream.value(const Left(CacheFailure())));
      l = await jalankan(
        TransactionEntity(
          id: 'split_s1',
          amount: 30000,
          category: 'food',
          type: TransactionType.expense,
          date: DateTime(2026, 9, 24),
          isFixed: false,
          isSynced: false,
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
        ),
      );
      expect([l.lockTitle, l.originUnopenable], [null, false]);
      verify(() => watch('s1')).called(2);
    },
  );
}
