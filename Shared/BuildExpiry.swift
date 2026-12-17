import Foundation

/// When this installed copy of the app stops running.
///
/// A copy installed from Xcode is signed with a provisioning profile that lasts about a year. Once it
/// expires neither the app nor the monitor extension can run, so nothing could lift a block that was
/// in force at that moment. Hardlock therefore lets go of everything a day early (`retireDate`).
enum BuildExpiry {
    /// Earliest expiry among the app's and the extension's profiles. Nil when there is no profile to read
    /// (an App Store or TestFlight copy, or the simulator), in which case nothing expires.
    static let date: Date? = {
        let bundle = Bundle.main.bundleURL
        var profiles = [bundle.appendingPathComponent("embedded.mobileprovision")]
        if bundle.pathExtension == "appex" {
            // Running as the extension: also read the containing app's profile.
            profiles.append(bundle.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("embedded.mobileprovision"))
        } else if let plugIns = Bundle.main.builtInPlugInsURL,
                  let items = try? FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil) {
            profiles += items.map { $0.appendingPathComponent("embedded.mobileprovision") }
        }
        return profiles.compactMap(expiry(of:)).min()
    }()

    /// From this moment Hardlock blocks nothing and releases every restriction.
    static let retireDate: Date? = date.map { $0.addingTimeInterval(-24 * 60 * 60) }

    static func isRetired(at now: Date) -> Bool {
        guard let retireDate else { return false }
        return now >= retireDate
    }

    /// A profile is a signed wrapper around an ordinary property list; pull the list out and read its date.
    private static func expiry(of url: URL) -> Date? {
        guard let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let body = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: body, options: [], format: nil),
              let fields = plist as? [String: Any] else { return nil }
        return fields["ExpirationDate"] as? Date
    }
}
