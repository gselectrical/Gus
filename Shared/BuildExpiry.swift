import Foundation

/// When this installed copy of the app stops running.
///
/// A copy installed from Xcode is signed with a provisioning profile that lasts about a year. Once it
/// expires neither the app nor the monitor extension can run, so nothing could lift a block that was
/// in force at that moment. Hardlock therefore lets go of everything a few days early (`retireDate`).
/// The release is not a timed event: it happens the first time the app is opened or iOS wakes the
/// extension on or after that date, which is why the window is several days and not one.
enum BuildExpiry {
    /// How long before expiry Hardlock stops blocking.
    static let retireMargin: TimeInterval = 3 * 24 * 60 * 60

    /// Expiry of every profile found: the app's and the extension's. Empty when there is none to read
    /// (an App Store or TestFlight copy, or the simulator), in which case nothing expires.
    private static let expiries: [Date] = {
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
        return profiles.compactMap(expiry(of:))
    }()

    /// When this copy stops running: the earliest profile expiry.
    static let date: Date? = expiries.min()

    /// When installing again from the Mac starts to help. Xcode keeps using a profile until it has
    /// lapsed, so a new copy only gets a new life once the last of them has.
    static let renewableFrom: Date? = expiries.max()

    /// From this moment Hardlock blocks nothing and releases every restriction.
    static let retireDate: Date? = date.map { $0.addingTimeInterval(-retireMargin) }

    static func isRetired(at now: Date) -> Bool {
        guard let retireDate else { return false }
        return now >= retireDate
    }

    /// A profile is a signed wrapper around an ordinary property list; pull the list out and read its date.
    static func expiry(of url: URL) -> Date? {
        guard let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let body = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: body, options: [], format: nil),
              let fields = plist as? [String: Any] else { return nil }
        return fields["ExpirationDate"] as? Date
    }
}
