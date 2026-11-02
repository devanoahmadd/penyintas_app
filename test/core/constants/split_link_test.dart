import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/constants/split_link.dart';

void main() {
  test('T2.1 · awalan split_ adalah penentu jalur (K1)', () {
    expect(splitTxIdOf('8f0c-uuid'), 'split_8f0c-uuid');
    expect(isSplitTxId('split_8f0c-uuid'), isTrue);
    expect(isSplitTxId('8f0c1d2e-0000-4000-8000-000000000000'), isFalse);
    expect(isSplitTxId('xsplit_abc'), isFalse);
  });
}
