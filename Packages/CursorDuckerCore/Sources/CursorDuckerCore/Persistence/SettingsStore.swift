import Foundation

public final class SettingsStore: @unchecked Sendable {
    public static let defaultKey = "com.cursorducker.settings.v1"

    private let userDefaults: UserDefaults
    private let storageKey: String
    private let lock = NSLock()
    private var currentSettings: AppSettings

    public init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = SettingsStore.defaultKey
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        if let data = userDefaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.currentSettings = decoded
        } else {
            self.currentSettings = .default
        }
    }

    public func load() -> AppSettings {
        lock.lock()
        defer { lock.unlock() }
        return currentSettings
    }

    public func save(_ settings: AppSettings) {
        lock.lock()
        currentSettings = settings
        lock.unlock()

        if let data = try? JSONEncoder().encode(settings) {
            userDefaults.set(data, forKey: storageKey)
        }
    }

    @discardableResult
    public func update(_ transform: (inout AppSettings) -> Void) -> AppSettings {
        lock.lock()
        var updated = currentSettings
        transform(&updated)
        currentSettings = updated
        lock.unlock()

        if let data = try? JSONEncoder().encode(updated) {
            userDefaults.set(data, forKey: storageKey)
        }
        return updated
    }

    @discardableResult
    public func resetToDefaults() -> AppSettings {
        save(.default)
        return .default
    }
}
