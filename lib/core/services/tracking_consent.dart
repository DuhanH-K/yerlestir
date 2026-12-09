import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class TrackingConsent {
  static const channel = MethodChannel('yerlestir/tracking');

  static Future<String> status() => _call('status');
  static Future<String> requestAfterUmp() => _call('request');

  static Future<String> _call(String method) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return 'notApplicable';
    }
    try {
      return await channel.invokeMethod<String>(method) ?? 'unavailable';
    } on PlatformException {
      return 'unavailable';
    } on MissingPluginException {
      return 'unavailable';
    }
  }
}
