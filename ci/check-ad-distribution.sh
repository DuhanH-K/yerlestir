#!/bin/sh
# Read-only preflight for separate Codemagic UI workflows. Does not build/upload.
set -eu
mode="${AD_RELEASE_CHANNEL:-production}"
target="${AD_FLUTTER_TARGET:-lib/main.dart}"
args="${AD_EXTRA_ARGS:-}"
case "$mode" in
  production)
    [ "$target" = 'lib/main.dart' ] || { echo 'Production requires lib/main.dart'; exit 1; }
    case "$args" in
      *AD_DIAGNOSTICS*|*AD_DISTRIBUTION*|*ad-diagnostics*|*ADS_TEST_DEVICE_HASH*|*ADS_DIAGNOSTIC_PRODUCTION_UNITS*|*main_ad_diagnostics*)
        echo 'Diagnostic arguments forbidden in production workflow'; exit 1 ;;
    esac
    ;;
  diagnostic)
    [ "$target" = 'lib/main_ad_diagnostics.dart' ] || { echo 'Wrong diagnostic target'; exit 1; }
    case "$args" in *--dart-define-from-file=config/ad-diagnostics.json*) ;; *) echo 'Diagnostic config missing'; exit 1 ;; esac
    if [ -n "${ADS_TEST_DEVICE_HASH:-}" ]; then
      printf '%s' "$ADS_TEST_DEVICE_HASH" | LC_ALL=C grep -Eq '^[a-fA-F0-9]{32}$' || {
        echo 'Use SDK test-device hash, never raw IDFA'; exit 1;
      }
    fi
    if [ "${ADS_DIAGNOSTIC_PRODUCTION_UNITS:-false}" != 'false' ]; then
      echo 'First diagnostic workflow is demo-only; production units disabled'; exit 1
    fi
    if [ "${DIAGNOSTIC_SUBMIT_TO_APP_STORE:-false}" != 'false' ]; then
      echo 'App Store submission forbidden in diagnostic workflow'; exit 1
    fi
    echo 'Diagnostic artifact: external TestFlight; App Store submission must remain disabled.'
    ;;
  *) echo 'Unknown AD_RELEASE_CHANNEL'; exit 1 ;;
esac
echo "Ad distribution preflight passed: $mode"
