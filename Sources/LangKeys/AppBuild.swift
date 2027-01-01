import AppKit

/// Which LangKeys this is. `build.sh` makes a staging app unless it is asked for a release: its
/// own name, icon, identifier and settings, so it can be installed beside the real one.
enum AppBuild {
    static let releaseID = "so.dou.langkeys"
    static let stagingID = "so.dou.langkeys.staging"

    /// A bare binary, without a bundle, is somebody developing too.
    static let isStaging = Bundle.main.bundleIdentifier != releaseID

    static let name = isStaging ? "LangKeys Staging" : "LangKeys"

    /// "2.0", or "2.0-staging (1a2b3c4+)", where the plus means changes that are not committed.
    static var version: String {
        let commit = Bundle.main.object(forInfoDictionaryKey: "LangKeysCommit") as? String
        return AppVersion.current.description + (commit.map { " (\($0))" } ?? "")
    }

    /// Two of them would both switch on a tap and both type a dictation: the one opened last stays.
    static func quitOther() {
        let other = isStaging ? releaseID : stagingID
        NSRunningApplication.runningApplications(withBundleIdentifier: other)
            .forEach { $0.terminate() }
    }

    /// Staging starts out with the settings of the release, and keeps its own from then on.
    static func copyReleaseSettings(to defaults: UserDefaults) {
        guard Bundle.main.bundleIdentifier == stagingID,
            defaults.persistentDomain(forName: stagingID)?["didSeedDefaults"] == nil,
            let settings = defaults.persistentDomain(forName: releaseID)
        else { return }
        // The rest of the domain belongs to AppKit.
        for (key, value) in settings where !key.hasPrefix("NS") { defaults.set(value, forKey: key) }
    }
}
