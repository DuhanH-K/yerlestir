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
    if export.get("testFlightInternalTestingOnly") is not True:
        raise SystemExit("Export options must enforce internal TestFlight only")
    print("Archive version/bundle/AdMob and internal-only export options verified. No upload performed.")


if __name__ == "__main__":
    main()
