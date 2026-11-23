import 'dart:io';

/// Installed for every test by test/flutter_test_config.dart. Any attempt to
/// create a real HttpClient (e.g. a non-injected `http.Client()` that would hit
/// https://ezbiz.co.in) fails the test immediately.
class NoNetworkHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    throw StateError(
      'Real network access is forbidden in tests. '
      'Inject a MockClient into ApiClient.',
    );
  }
}
