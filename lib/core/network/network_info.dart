import 'package:connectivity_plus/connectivity_plus.dart';

/// Apakah HP punya sambungan. Bukan jaminan servernya terjangkau: itu baru
/// diketahui saat mengirim, dan tiap kiriman punya batas waktunya sendiri.
abstract class NetworkInfo {
  Future<bool> get isConnected;

  /// `false` ikut dipancarkan saat sambungan putus.
  Stream<bool> get onConnectivityChanged;
}

class NetworkInfoImpl implements NetworkInfo {
  const NetworkInfoImpl(this._connectivity);

  final Connectivity _connectivity;

  @override
  Future<bool> get isConnected async =>
      _tersambung(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged.map(_tersambung);

  static bool _tersambung(List<ConnectivityResult> hasil) =>
      hasil.any((r) => r != ConnectivityResult.none);
}
