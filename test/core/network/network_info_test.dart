import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/network/network_info.dart';

class _Connectivity extends Mock implements Connectivity {}

void main() {
  late _Connectivity connectivity;
  setUp(() => connectivity = _Connectivity());

  test(
    'isConnected: wifi → true tanpa permintaan HTTP; none → false',
    () async {
      when(
        () => connectivity.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.wifi]);
      expect(
        await HttpOverrides.runZoned(
          () => NetworkInfoImpl(connectivity).isConnected,
          createHttpClient: (_) => throw StateError('ada permintaan HTTP'),
        ),
        isTrue,
      );
      when(
        () => connectivity.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.none]);
      expect(await NetworkInfoImpl(connectivity).isConnected, isFalse);
    },
  );

  test('onConnectivityChanged memancarkan putus dan sambung', () async {
    when(() => connectivity.onConnectivityChanged).thenAnswer(
      (_) => Stream.fromIterable([
        [ConnectivityResult.none],
        [ConnectivityResult.none, ConnectivityResult.mobile],
      ]),
    );
    expect(await NetworkInfoImpl(connectivity).onConnectivityChanged.toList(), [
      false,
      true,
    ]);
  });
}
