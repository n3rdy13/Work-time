import Foundation

/// The App Group the app and the widget extension both use.
/// Other apps may share this group, so every key and file name starts with "worktime.".
enum SharedGroup {
    static let id = "group.junweifu.top"
    static let testNumberKey = "worktime.test.number"

    /// False when the signed app or extension didn't get the App Group entitlement.
    /// UserDefaults(suiteName:) gives no error in that case, so check the container instead.
    static var isAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) != nil
    }

    static var defaults: UserDefaults? {
        isAvailable ? UserDefaults(suiteName: id) : nil
    }

    static var testNumber: Int? {
        get { defaults?.object(forKey: testNumberKey) as? Int }
        set { defaults?.set(newValue, forKey: testNumberKey) }
    }
}
