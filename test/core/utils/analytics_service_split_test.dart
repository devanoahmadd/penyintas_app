import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/features/split/domain/services/split_item_bucket.dart';

class _Fa extends Mock implements FirebaseAnalytics {}

void main() {
  late _Fa fa;
  late AnalyticsService svc;
  setUp(() {
    fa = _Fa();
    svc = AnalyticsService(fa);
    when(
      () => fa.logEvent(
        name: any(named: 'name'),
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async {});
  });

  test('T31.1 · bucket item: 0 | 1-5 | 6-15 | 16+', () {
    expect([0, 1, 5, 6, 15, 16, 100].map(splitItemCountBucket), [
      '0',
      '1-5',
      '1-5',
      '6-15',
      '6-15',
      '16+',
      '16+',
    ]);
  });

  test(
    'T31.2 · split_saved: parameter tepat empat, nilai String/num saja, tanpa data pribadi',
    () async {
      await svc.logSplitSaved(
        mode: 'itemized',
        participantCount: 3,
        itemCountBucket: '1-5',
        isEdit: true,
      );
      final p =
          verify(
                () => fa.logEvent(
                  name: 'split_saved',
                  parameters: captureAny(named: 'parameters'),
                ),
              ).captured.single
              as Map<String, Object>;
      expect(p, {
        'mode': 'itemized',
        'participant_count': 3,
        'item_count_bucket': '1-5',
        'is_edit': 1,
      });
      expect(p.values.every((v) => v is String || v is num), isTrue);
    },
  );

  test(
    'T31.2b · privasi: tak ada kunci judul/nama/nominal pada split_saved',
    () async {
      await svc.logSplitSaved(
        mode: 'equal',
        participantCount: 2,
        itemCountBucket: '0',
        isEdit: false,
      );
      final p =
          verify(
                () => fa.logEvent(
                  name: 'split_saved',
                  parameters: captureAny(named: 'parameters'),
                ),
              ).captured.single
              as Map<String, Object>;
      for (final k in p.keys) {
        expect(k, isNot(contains('title')));
        expect(k, isNot(contains('judul')));
        expect(k, isNot(contains('name')));
        expect(k, isNot(contains('amount')));
      }
      expect(p.values, everyElement(isNot(equals('Warung'))));
    },
  );

  test(
    'T31.3 · split_shared {format} & split_recorded tanpa parameter',
    () async {
      await svc.logSplitShared(format: 'image');
      await svc.logSplitRecorded();
      verify(
        () =>
            fa.logEvent(name: 'split_shared', parameters: {'format': 'image'}),
      ).called(1);
      verify(
        () => fa.logEvent(
          name: 'split_recorded',
          parameters: any(named: 'parameters'),
        ),
      ).called(1);
    },
  );

  test(
    'T31.4 · galat Analytics ditelan — tak pernah sampai ke pemanggil',
    () async {
      when(
        () => fa.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      ).thenThrow(Exception('x'));
      await expectLater(
        svc.logSplitSaved(
          mode: 'equal',
          participantCount: 2,
          itemCountBucket: '0',
          isEdit: false,
        ),
        completes,
      );
      await expectLater(svc.logSplitShared(format: 'text'), completes);
      await expectLater(svc.logSplitRecorded(), completes);
    },
  );
}
