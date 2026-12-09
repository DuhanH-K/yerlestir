import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Enabled only by the dedicated entrypoint. No preference or remote toggle.
class AdDiagnostics {
  static bool get enabled => _enabled;
  static bool _enabled = false;
  static const productionUnitsRequested = bool.fromEnvironment(
    'ADS_DIAGNOSTIC_PRODUCTION_UNITS',
  );
  static bool _inspectorVerified = false;
  static bool get useProductionUnits =>
      enabled && productionUnitsRequested && _inspectorVerified;
  static const deviceId = String.fromEnvironment('ADS_TEST_DEVICE_HASH');
  static final revision = ValueNotifier<int>(0);
  static final counts = <String, int>{};
  static final events = <String>[];
  static final responses = <String, String>{};
  static String adapters = 'SDK henüz başlatılmadı';
  static String att = 'Kontrol edilmedi';
  static String ump = 'Kontrol edilmedi';
  static bool _scheduled = false;

  static void enableForDiagnosticEntrypoint() {
    const allowed =
        bool.fromEnvironment('AD_DIAGNOSTICS') &&
        String.fromEnvironment('AD_DISTRIBUTION') == 'diagnostic';
    if (!allowed) {
      throw StateError(
        'Diagnostic entrypoint requires explicit diagnostic distribution.',
      );
    }
    // SDK hash only. A raw UUID/IDFA is deliberately rejected.
    if (deviceId.isNotEmpty &&
        !RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(deviceId)) {
      throw StateError(
        'ADS_TEST_DEVICE_HASH must be the SDK 32-character hash, not an IDFA.',
      );
    }
    if (productionUnitsRequested && deviceId.isEmpty) {
      throw StateError(
        'Production-unit diagnostics requires the SDK test-device hash.',
      );
    }
    _enabled = true;
  }

  /// Inspector is supported only on SDK-recognized test devices. Fail closed
  /// on inspector error; a correctly formatted hash alone is not verification.
  static bool inspectorClosed({required bool succeeded}) {
    if (!enabled || !productionUnitsRequested || deviceId.isEmpty) return false;
    _inspectorVerified = succeeded;
    changed();
    return useProductionUnits;
  }

  static void record(String format, String message) {
    if (!enabled) return;
    if (message.length > 2000) message = message.substring(0, 2000);
    final event = message.split(' ').first;
    final key = '$format/$event';
    counts[key] = (counts[key] ?? 0) + 1;
    events.insert(
      0,
      '${DateTime.now().toUtc().toIso8601String()} '
      '[${defaultTargetPlatform.name}][$format] $message',
    );
    if (events.length > 80) events.removeLast();
    changed();
  }

  static void response(String format, ResponseInfo? info) {
    if (!enabled || info == null) return;
    // Keep the latest response per format, never persist or upload diagnostics.
    final value = info.toString();
    responses[format] = value.length > 12000
        ? value.substring(0, 12000)
        : value;
    changed();
  }

  static void changed() {
    if (!enabled || _scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      revision.value++;
    });
  }
}
