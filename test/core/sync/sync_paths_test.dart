import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/sync/sync_paths.dart';

void main() {
  test('T8.1 · isSplitSyncPath & transactionIdFromSyncPath', () {
    expect(isSplitSyncPath('users/u1/splits/abc'), isTrue);
    expect(isSplitSyncPath('users/u1/transactions/split_abc'), isTrue);
    expect(isSplitSyncPath('users/u1/transactions/abc'), isFalse);
    expect(isSplitSyncPath('users/u1/goals/abc'), isFalse);
    expect(isSplitSyncPath('users/u1/splits'), isFalse);
    expect(isSplitDocPath('users/u1/splits/abc'), isTrue);
    expect(isSplitDocPath('users/u1/transactions/split_abc'), isFalse);
    expect(
      transactionIdFromSyncPath('users/u1/transactions/split_abc'),
      'split_abc',
    );
    expect(transactionIdFromSyncPath('users/u1/transactions/uuid-1'), 'uuid-1');
    expect(transactionIdFromSyncPath('users/u1/goals/uuid-1'), isNull);
  });
}
