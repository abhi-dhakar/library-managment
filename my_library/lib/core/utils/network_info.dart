import 'package:connectivity_plus/connectivity_plus.dart';

/// Abstraction over device connectivity so the app can react to online /
/// offline state without the UI depending on a specific plugin.
class NetworkInfo {
  NetworkInfo(this._connectivity);

  final Connectivity _connectivity;

  /// Whether the device currently has any connectivity.
  ///
  /// Note: "connected" does not guarantee internet access; it means a network
  /// interface is up. Treat this as a best-effort hint.
  Future<bool> get isConnected async {
    final results = await _connectivity.checkConnectivity();
    return !results.contains(ConnectivityResult.none);
  }

  /// Stream of connectivity results; emits whenever connectivity changes.
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged;
}
