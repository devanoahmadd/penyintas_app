import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/config/firebase_lokal.dart';

void main() {
  test('build rilis tidak pernah memakai Firebase lokal', () {
    expect(hostFirebaseLokal(debug: false, nilai: '10.0.2.2'), isNull);
  });

  test('debug tanpa opsi → Firebase biasa', () {
    expect(hostFirebaseLokal(debug: true, nilai: ''), isNull);
  });

  test('debug dengan opsi → host itu', () {
    expect(hostFirebaseLokal(debug: true, nilai: '10.0.2.2'), '10.0.2.2');
  });
}
