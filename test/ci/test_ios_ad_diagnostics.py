import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("prepare", ROOT / "ci/prepare-ios-ad-diagnostics.py")
prepare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prepare)


class DiagnosticPreparationTests(unittest.TestCase):
    def test_next_number_uses_remote_and_local_maximum(self):
        self.assertEqual(prepare.next_build_number("17\n", 11), 18)
        self.assertEqual(prepare.next_build_number("7", 11), 12)

    def test_api_errors_never_fall_back_to_local_number(self):
        for response in ("", "0", "null", "error 401", "1.2", "17\nlog text"):
            with self.assertRaises(ValueError):
                prepare.next_build_number(response, 11)

    def test_runner_updates_do_not_change_tests_or_signing(self):
        text = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        result = prepare.update_runner_project(text, "1.0.6", 18)
        self.assertEqual(result.count("CURRENT_PROJECT_VERSION = 18;"), 3)
        self.assertEqual(result.count("MARKETING_VERSION = 1.0.6;"), 3)
        self.assertEqual(result.count("CURRENT_PROJECT_VERSION = 1;"), 3)
        # Reversing only new version fields must recover original source.
        self.assertEqual(result.replace("CURRENT_PROJECT_VERSION = 18;", "CURRENT_PROJECT_VERSION = 11;")
                         .replace("MARKETING_VERSION = 1.0.6;", "MARKETING_VERSION = 1.0.5;"), text)

    def test_hash_validation_and_real_unit_gate(self):
        base = {"AD_DIAGNOSTICS": "true", "AD_DISTRIBUTION": "diagnostic"}
        self.assertEqual(prepare.diagnostic_defines(base, "", False)["ADS_DIAGNOSTIC_PRODUCTION_UNITS"], "false")
        with self.assertRaises(ValueError):
            prepare.diagnostic_defines(base, "", True)
        with self.assertRaises(ValueError):
            prepare.diagnostic_defines(base, "12345678-1234-1234-1234-123456789abc", True)
        self.assertEqual(prepare.diagnostic_defines(base, "a" * 32, True)["ADS_TEST_DEVICE_HASH"], "a" * 32)

    def test_preparation_only_updates_temporary_ci_checkout(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "ios/Runner.xcodeproj").mkdir(parents=True)
            (root / "config").mkdir()
            source = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
            (root / "ios/Runner.xcodeproj/project.pbxproj").write_text(source)
            (root / "config/ad-diagnostics.json").write_text((ROOT / "config/ad-diagnostics.json").read_text())
            env = {"AD_RELEASE_CHANNEL": "diagnostic", "CM_BUILD_DIR": str(root),
                   "CM_ENV": str(root / "cm.env"), "APP_APPLE_ID": "123456789",
                   "DIAGNOSTIC_VERSION": "1.0.6", "XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS":
                   '{"testFlightInternalTestingOnly":false}'}
            previous = Path.cwd()
            try:
                os.chdir(root)
                with patch.dict(os.environ, env, clear=True), patch.object(
                    prepare.subprocess, "check_output", return_value="17\n"
                ) as api, contextlib.redirect_stdout(io.StringIO()):
                    prepare.main()
                self.assertIn("--all-versions", api.call_args.args[0])
                # Distribution mistakes are rejected before another Apple API call.
                with patch.dict(os.environ, {**env, "DIAGNOSTIC_SUBMIT_TO_APP_STORE": "true"}, clear=True):
                    with self.assertRaises(SystemExit):
                        prepare.main()
                with patch.dict(os.environ, {**env, "XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS": '{"testFlightInternalTestingOnly":true}'}, clear=True):
                    with self.assertRaises(SystemExit):
                        prepare.main()
                state = json.loads((root / ".codemagic-ad-diagnostics/expected.json").read_text())
                self.assertEqual(state["build"], "18")
                self.assertFalse(state["internal_only"])
                self.assertFalse(state["app_store_submit"])
                self.assertIn("YERLESTIR_DIAGNOSTIC_BUILD_NUMBER=18", (root / "cm.env").read_text())
            finally:
                os.chdir(previous)
            self.assertEqual((ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text(), source)

    def test_external_export_accepts_omitted_or_false_flag_only(self):
        prepare.validate_export_options({})
        prepare.validate_export_options({"testFlightInternalTestingOnly": False})
        for value in (True, "false", None, 0):
            with self.assertRaises(SystemExit):
                prepare.validate_export_options({"testFlightInternalTestingOnly": value})
        with self.assertRaises(SystemExit):
            prepare.validate_export_options([])

    def test_script_refuses_non_codemagic_execution(self):
        with patch.dict(os.environ, {}, clear=True):
            with self.assertRaises(SystemExit):
                prepare.main()

    def test_archive_guard_rejects_wrong_build_and_internal_only_export(self):
        spec = importlib.util.spec_from_file_location("verify", ROOT / "ci/verify-ios-ad-diagnostics.py")
        verify = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(verify)
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            state = root / ".codemagic-ad-diagnostics"
            state.mkdir()
            expected = {"bundle_id": "com.yerlestir.game.yerlestir", "version": "1.0.6", "build": "18", "internal_only": False, "app_store_submit": False}
            (state / "expected.json").write_text(json.dumps(expected))
            plist = root / "build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app/Info.plist"
            plist.parent.mkdir(parents=True)
            info = {"CFBundleIdentifier": expected["bundle_id"], "CFBundleShortVersionString": "1.0.6",
                    "CFBundleVersion": "18", "GADApplicationIdentifier": "ca-app-pub-4879558726064660~4522234287"}
            plist.write_bytes(plistlib.dumps(info))
            export = root / "export.plist"
            export.write_bytes(plistlib.dumps({"testFlightInternalTestingOnly": False}))
            env = {"AD_RELEASE_CHANNEL": "diagnostic", "CM_BUILD_DIR": str(root),
                   "DIAGNOSTIC_EXPORT_OPTIONS_PATH": str(export)}
            with patch.dict(os.environ, env, clear=True), contextlib.redirect_stdout(io.StringIO()):
                verify.main()
                export.write_bytes(plistlib.dumps({}))
                verify.main()
                with patch.dict(os.environ, {**env, "DIAGNOSTIC_SUBMIT_TO_APP_STORE": "true"}, clear=True):
                    with self.assertRaises(SystemExit):
                        verify.main()
                info["CFBundleVersion"] = "11"
                plist.write_bytes(plistlib.dumps(info))
                with self.assertRaises(SystemExit):
                    verify.main()
                info["CFBundleVersion"] = "18"
                plist.write_bytes(plistlib.dumps(info))
                export.write_bytes(plistlib.dumps({"testFlightInternalTestingOnly": True}))
                with self.assertRaises(SystemExit):
                    verify.main()


if __name__ == "__main__":
    unittest.main()
