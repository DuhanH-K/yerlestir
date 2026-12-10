"""Codemagic pre-build only: read ASC, prepare isolated checkout. Never build/upload."""
import json
import os
from pathlib import Path
import re
import subprocess


def next_build_number(remote: str, local: int) -> int:
    if not re.fullmatch(r"[1-9][0-9]*", remote.strip()):
        raise ValueError("ASC must return a positive integer build. No fallback on API/parse error.")
    return max(int(remote.strip()), local) + 1


def update_runner_project(text: str, version: str, number: int) -> str:
    changed = 0

    def update(match):
        nonlocal changed
        block = match.group(0)
        if "PRODUCT_BUNDLE_IDENTIFIER = com.yerlestir.game.yerlestir;" not in block:
            return block
        block, a = re.subn(r"CURRENT_PROJECT_VERSION = [^;]+;", f"CURRENT_PROJECT_VERSION = {number};", block)
        block, b = re.subn(r"MARKETING_VERSION = [^;]+;", f"MARKETING_VERSION = {version};", block)
        if (a, b) != (1, 1):
            raise ValueError("Unexpected Runner version configuration")
        changed += 1
        return block

    result = re.sub(r"[A-F0-9]{24} /\* (?:Debug|Release|Profile) \*/ = \{.*?\n\t\t\};", update, text, flags=re.S)
    if changed != 3:
        raise ValueError(f"Expected three Runner configurations, found {changed}")
    return result


def diagnostic_defines(base: dict, device_hash: str, real_units: bool) -> dict:
    expected = {"AD_DIAGNOSTICS": "true", "AD_DISTRIBUTION": "diagnostic"}
    if any(base.get(k) != v for k, v in expected.items()) or any(
        k not in {*expected, "ADS_DIAGNOSTIC_PRODUCTION_UNITS", "ADS_TEST_DEVICE_HASH"} for k in base
    ) or base.get("ADS_DIAGNOSTIC_PRODUCTION_UNITS", "false") != "false" or base.get("ADS_TEST_DEVICE_HASH", "") != "":
        raise ValueError("Unexpected base diagnostic configuration")
    if device_hash and not re.fullmatch(r"[a-fA-F0-9]{32}", device_hash):
        raise ValueError("Use the SDK test-device hash, never a raw IDFA")
    if real_units and not device_hash:
        raise ValueError("Production-unit tests require a SDK test-device hash")
    return {**base, "ADS_TEST_DEVICE_HASH": device_hash,
            "ADS_DIAGNOSTIC_PRODUCTION_UNITS": str(real_units).lower()}


def validate_export_options(export):
    if not isinstance(export, dict):
        raise SystemExit("Export options must be a JSON object")
    if "testFlightInternalTestingOnly" in export and export["testFlightInternalTestingOnly"] is not False:
        raise SystemExit("External TestFlight requires internal-only export disabled or omitted")


def main():
    if os.environ.get("AD_RELEASE_CHANNEL") != "diagnostic" or not os.environ.get("CM_BUILD_DIR"):
        raise SystemExit("Run only in the separate Codemagic diagnostic workflow")
    root = Path(os.environ["CM_BUILD_DIR"]).resolve()
    if root != Path.cwd().resolve():
        raise SystemExit("Run from CM_BUILD_DIR")
    app_id = os.environ.get("APP_APPLE_ID", "")
    version = os.environ.get("DIAGNOSTIC_VERSION", "")
    if not re.fullmatch(r"[0-9]+", app_id):
        raise SystemExit("Set actual App Store Connect numeric APP_APPLE_ID")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Set DIAGNOSTIC_VERSION after checking ASC; no guessed marketing version")
    export = json.loads(os.environ.get("XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS", "{}"))
    validate_export_options(export)
    if os.environ.get("DIAGNOSTIC_SUBMIT_TO_APP_STORE", "false") != "false":
        raise SystemExit("App Store submission is forbidden in the diagnostic workflow")
    base = json.loads((root / "config/ad-diagnostics.json").read_text())
    flag = os.environ.get("ADS_DIAGNOSTIC_PRODUCTION_UNITS", "false")
    if flag != "false":
        raise SystemExit("First diagnostic workflow is demo-only. Production-unit activation requires separate approval.")
    defines = diagnostic_defines(base, os.environ.get("ADS_TEST_DEVICE_HASH", ""), flag == "true")
    project = root / "ios/Runner.xcodeproj/project.pbxproj"
    source = project.read_text()
    # Read every Runner build, excluding RunnerTests.
    blocks = re.findall(r"[A-F0-9]{24} /\* (?:Debug|Release|Profile) \*/ = \{.*?\n\t\t\};", source, re.S)
    local = max(int(re.search(r"CURRENT_PROJECT_VERSION = ([0-9]+);", b)[1])
                for b in blocks if "PRODUCT_BUNDLE_IDENTIFIER = com.yerlestir.game.yerlestir;" in b)
    # Read-only Apple API action, all versions and both App Store/TestFlight.
    # Credentials are taken from protected Codemagic environment variables.
    remote = subprocess.check_output([
        "app-store-connect", "get-latest-build-number", app_id,
        "--platform", "IOS", "--all-versions", "--silent",
    ], text=True)
    number = next_build_number(remote, local)
    updated = update_runner_project(source, version, number)
    state = root / ".codemagic-ad-diagnostics"
    state.mkdir(exist_ok=True)
    (state / "defines.json").write_text(json.dumps(defines, indent=2) + "\n")
    (state / "expected.json").write_text(json.dumps({
        "version": version, "build": str(number), "remote_build": remote.strip(),
        "bundle_id": "com.yerlestir.game.yerlestir", "internal_only": False, "app_store_submit": False,
    }, indent=2) + "\n")
    # Only the transient CI checkout changes; Android/pubspec/signing untouched.
    project.write_text(updated)
    with open(os.environ["CM_ENV"], "a") as env:
        env.write(f"\nYERLESTIR_DIAGNOSTIC_BUILD_NUMBER={number}\nYERLESTIR_DIAGNOSTIC_VERSION={version}\n")
    print(f"ASC latest build={remote.strip()}; diagnostic={version} ({number}); external TestFlight eligible; App Store auto-submit forbidden")
    print("No build or upload was performed by this preparation script.")


if __name__ == "__main__":
    main()
