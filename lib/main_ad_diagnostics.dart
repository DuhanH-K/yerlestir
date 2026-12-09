import 'core/services/ad_diagnostics.dart';
import 'main.dart' as production;

/// TestFlight-only entrypoint. Starts with demo units; real units require test-device Inspector verification.
Future<void> main() async {
  AdDiagnostics.enableForDiagnosticEntrypoint();
  await production.main();
}
