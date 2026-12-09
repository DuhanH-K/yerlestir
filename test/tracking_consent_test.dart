import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yerlestir/core/services/tracking_consent.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(TrackingConsent.channel, null);
  });
  test('Android never calls ATT native channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(
      TrackingConsent.channel,
      (_) async => fail('Native ATT on Android'),
    );
    expect(await TrackingConsent.requestAfterUmp(), 'notApplicable');
  });
  for (final status in [
    'authorized',
    'denied',
    'restricted',
    'notDetermined',
  ]) {
    test(
      'iOS preserves native $status result without treating denial as error',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        messenger.setMockMethodCallHandler(
          TrackingConsent.channel,
          (_) async => status,
        );
        expect(await TrackingConsent.requestAfterUmp(), status);
        expect(await TrackingConsent.status(), status);
      },
    );
  }
  test('Missing native bridge does not break ad initialization', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await TrackingConsent.requestAfterUmp(), 'unavailable');
  });
}
