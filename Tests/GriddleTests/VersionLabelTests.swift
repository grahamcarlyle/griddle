import Testing
@testable import GriddleLib

@Suite("Settings version label")
struct VersionLabelTests {
    @Test("release builds show the version")
    func release() {
        #expect(SettingsView.versionLabel(info: ["CFBundleShortVersionString": "50"]) == "v50")
    }

    @Test("local builds show when they were built")
    func local() {
        #expect(SettingsView.versionLabel(info: ["GriddleBuildDate": "2026-12-24 11:45"]) == "dev (built 2026-12-24 11:45)")
    }

    @Test("builds without build.sh show dev")
    func unpackaged() {
        #expect(SettingsView.versionLabel(info: [:]) == "dev")
    }
}
