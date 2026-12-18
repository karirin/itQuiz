"""Exercise the startup reporter without Firebase or a device."""
from pathlib import Path
import subprocess
import tempfile
import unittest


APP = Path(__file__).resolve().parents[1]


class LaunchDiagnosticsTests(unittest.TestCase):
    def test_progress_and_sanitized_failures(self):
        source = (APP / "Managers/LaunchDiagnostics.swift").read_text()
        stub = """
        @MainActor final class Crashlytics {
            static let shared = Crashlytics()
            static func crashlytics() -> Crashlytics { shared }
            var enabled = false
            var keys = [String: Any]()
            var logs = [String]()
            var errors = [NSError]()
            func isCrashlyticsCollectionEnabled() -> Bool { enabled }
            func setCustomValue(_ value: Any, forKey key: String) { keys[key] = value }
            func log(_ value: String) { logs.append(value) }
            func record(error: NSError) { errors.append(error) }
        }
        """
        checks = """
        let reporter = Crashlytics.shared
        LaunchDiagnostics.start(firstLaunch: true)
        LaunchDiagnostics.advance(.loading)
        LaunchDiagnostics.failed(.profile)
        precondition(reporter.keys.isEmpty && reporter.logs.isEmpty && reporter.errors.isEmpty)
        reporter.enabled = true
        LaunchDiagnostics.start(firstLaunch: true)
        for stage in [LaunchDiagnostics.Stage.loading, .welcome, .home, .quiz, .answered, .quiz] {
            LaunchDiagnostics.advance(stage)
        }
        precondition(reporter.keys["first_launch"] as? Bool == true)
        precondition(reporter.keys["launch_stage"] as? String == "answered")
        precondition(reporter.logs.count == 5)
        let error = NSError(domain: "private", code: 17020,
                            userInfo: [NSLocalizedDescriptionKey: "private data"])
        LaunchDiagnostics.failed(.authentication, error: error)
        LaunchDiagnostics.failed(.authentication)
        LaunchDiagnostics.failed(.profile)
        precondition(reporter.errors.count == 2)
        let report = reporter.errors[0]
        precondition(report.domain == "ITQuest.Startup" && report.code == 2)
        precondition(report.userInfo["underlying_code"] as? Int == 17020)
        precondition(Set(report.userInfo.keys) == ["operation", "underlying_code"])
        """
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "main.swift"
            path.write_text(source.replace("import FirebaseCrashlytics", stub) + "\n" + checks)
            subprocess.run(["xcrun", "swift", "-swift-version", "6", str(path)], check=True)

    def test_release_settings(self):
        project = (APP.parent / "it.xcodeproj/project.pbxproj").read_text()
        self.assertIn("FirebaseCrashlytics in Frameworks", project)
        self.assertIn("LaunchDiagnostics.swift in Sources", project)
        self.assertEqual(project.count('QUEST_CRASHLYTICS_ENABLED = NO;'), 2)
        self.assertEqual(project.count('"QUEST_CRASHLYTICS_ENABLED[sdk=iphoneos*]" = YES;'), 1)
        self.assertIn("$(QUEST_CRASHLYTICS_ENABLED)", (APP / "Info.plist").read_text())
        self.assertIn("Crashlytics/run", project)
        self.assertIn("GoogleService-Info.plist", project)
        self.assertIn("DWARF_DSYM_FILE_NAME", project)
        for source, markers in {
            'App/itApp.swift': ['start(firstLaunch:', 'failed(.restore'],
            'App/ContentView.swift': ['advance(.welcome)', 'advance(.home)', 'failed(.homeTimeout)'],
            'App/RootView.swift': ['advance(.loading)', 'failed(.startupTimeout)'],
            'Managers/AuthManager.swift': ['failed(.authentication', 'failed(.profile'],
            'Quiz/QuizView.swift': ['advance(.quiz)', 'advance(.answered)'],
        }.items():
            text = (APP / source).read_text()
            for marker in markers:
                self.assertIn("LaunchDiagnostics." + marker, text)


if __name__ == "__main__":
    unittest.main()
