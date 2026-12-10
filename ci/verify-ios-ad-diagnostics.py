"""Codemagic post-build/pre-publish guard. Reads archive/export, never uploads."""
import json
import os
from pathlib import Path
import plistlib


def main():
    if os.environ.get("AD_RELEASE_CHANNEL") != "diagnostic":
        raise SystemExit("Diagnostic workflow only")
    root = Path(os.environ["CM_BUILD_DIR"]).resolve()
    expected = json.loads((root / ".codemagic-ad-diagnostics/expected.json").read_text())
    candidates = list((root / "build/ios").rglob("*.xcarchive/Products/Applications/*.app/Info.plist"))
    if len(candidates) != 1:
        raise SystemExit("Expected exactly one fresh iOS archive; inspect archive location")
    with candidates[0].open("rb") as f:
        info = plistlib.load(f)
    for key, value in {"CFBundleIdentifier": expected["bundle_id"],
                       "CFBundleShortVersionString": expected["version"],
                       "CFBundleVersion": expected["build"],
                       "GADApplicationIdentifier": "ca-app-pub-4879558726064660~4522234287"}.items():
        if str(info.get(key)) != value:
            raise SystemExit(f"Archive validation failed: {key}")
    export_path = Path(os.environ["DIAGNOSTIC_EXPORT_OPTIONS_PATH"]) if os.environ.get("DIAGNOSTIC_EXPORT_OPTIONS_PATH") else Path.home() / "export_options.plist"
    with export_path.open("rb") as f:
        export = plistlib.load(f)
    if not isinstance(export, dict):
        raise SystemExit("Export options must be a plist dictionary")
    if "testFlightInternalTestingOnly" in export and export["testFlightInternalTestingOnly"] is not False:
        raise SystemExit("Internal-only archive export cannot be distributed to external testers")
    if expected.get("internal_only") is not False or expected.get("app_store_submit") is not False:
        raise SystemExit("Expected an external-TestFlight diagnostic preparation with App Store submission disabled")
    if os.environ.get("DIAGNOSTIC_SUBMIT_TO_APP_STORE", "false") != "false":
        raise SystemExit("App Store submission is forbidden in the diagnostic workflow")
    print("Archive version/bundle/AdMob and external-TestFlight export verified. App Store auto-submit forbidden. No upload performed.")


if __name__ == "__main__":
    main()
