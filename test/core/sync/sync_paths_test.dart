import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/sync/sync_paths.dart';

void main() {
  test('T8.1 · isSplitDocPath & transactionIdFromSyncPath', () {
    expect(isSplitDocPath('users/u1/splits/abc'), isTrue);
    expect(isSplitDocPath('users/u1/transactions/split_abc'), isFalse);
    expect(
      transactionIdFromSyncPath('users/u1/transactions/split_abc'),
      'split_abc',
    );
    expect(transactionIdFromSyncPath('users/u1/transactions/uuid-1'), 'uuid-1');
    expect(transactionIdFromSyncPath('users/u1/goals/uuid-1'), isNull);
  });

  test('streakDayKeyFromSyncPath & challengeWeekKeyFromSyncPath', () {
    expect(
      streakDayKeyFromSyncPath('users/u1/streak_marks/20260903'),
      20260903,
    );
    expect(streakDayKeyFromSyncPath('users/u1/streak_marks/x'), isNull);
    expect(streakDayKeyFromSyncPath('users/u1/challenges/20260831'), isNull);
    expect(
      challengeWeekKeyFromSyncPath('users/u1/challenges/20260831'),
      20260831,
    );
    expect(
      challengeWeekKeyFromSyncPath('users/u1/streak_marks/20260903'),
      isNull,
    );
  });

  test('isMalformedSyncPath', () {
    for (final p in ['users/{uid}/goals/a', 'users/u1/goals', 'users/u1/a/']) {
      expect(isMalformedSyncPath(p), isTrue, reason: p);
    }
    expect(isMalformedSyncPath('users/u1/goals/a'), isFalse);
  });
}
