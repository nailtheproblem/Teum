import Foundation

// The signed host and extension must have the same App Group entitlement
// and TeumAppGroup Info.plist value. No window titles or task names cross it.
struct TeumSnapshot: Codable {
    enum Mode: String, Codable { case waiting, movement, rest, paused }
    static let kind = "TeumMovement"
    static let key = "TeumMovementSnapshot"
    let mode: Mode
    let captured: Date
    let deadline: Date?
    let workMinutes: Int

    static var store: UserDefaults? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "TeumAppGroup") as? String,
              !group.isEmpty, !group.contains("$"),
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return nil }
        return UserDefaults(suiteName: group)
    }

    static func read() -> Self? {
        guard let data = store?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}
