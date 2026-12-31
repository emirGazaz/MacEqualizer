import Foundation

struct Profiles: Codable, Equatable {
    struct Profile: Codable, Equatable {
        var name: String
        var gains = [0, 0, 0, 0, 0, 0]
        var advanced: Bool?
        var advancedGains: [Int]?
        var basicPreset: String?
        var advancedPreset: String?

        var current: [Int] {
            get { advanced == true ? advancedGains ?? Profiles.expand(gains) : gains }
            set {
                if advanced == true { advancedGains = newValue }
                else { gains = newValue }
            }
        }
    }

    // Simple bands occupy the odd indices. Both modes share the same DSP.
    static func expand(_ simple: [Int]) -> [Int] {
        simple.dropLast().flatMap { [0, $0] } + [simple.last ?? 0]
    }

    var advanced: Bool {
        get { devices[selected]?.advanced == true }
        set {
            if newValue, let profile = devices[selected], profile.advancedGains == nil {
                devices[selected]?.advancedGains = Self.expand(profile.gains)
            }
            devices[selected]?.advanced = newValue
        }
    }

    private(set) var devices: [String: Profile] = [:]
    private(set) var active = ""
    var selected = ""
    private enum CodingKeys: CodingKey { case devices }

    init(data: Data?) {
        if let data, let saved = try? JSONDecoder().decode(Self.self, from: data) {
            devices = saved.devices.filter { key, profile in
                !key.isEmpty && profile.gains.count == 6 && profile.gains.allSatisfy { (-12...12).contains($0) }
                    && (profile.advancedGains.map { $0.count == 11 && $0.allSatisfy { (-24...24).contains($0) } } ?? true)
            }
        }
    }

    mutating func refresh(outputs: [String: String], current: String) {
        for (uid, name) in outputs where !uid.isEmpty {
            devices[uid, default: Profile(name: name)].name = name
        }
        if !current.isEmpty && devices[current] == nil {
            devices[current] = Profile(name: "Ses çıkışı")
        }
        if current != active && !current.isEmpty { selected = current }
        active = current
        if devices[selected] == nil { selected = devices.keys.sorted().first ?? "" }
    }

    var gains: [Int] {
        get { devices[selected]?.current ?? Profile(name: "").gains }
        set { devices[selected]?.current = newValue }
    }

    var presetName: String? {
        get { advanced ? devices[selected]?.advancedPreset : devices[selected]?.basicPreset }
        set {
            if advanced { devices[selected]?.advancedPreset = newValue }
            else { devices[selected]?.basicPreset = newValue }
        }
    }

    mutating func forgetPreset(_ name: String) {
        for id in Array(devices.keys) {
            if devices[id]?.basicPreset == name { devices[id]?.basicPreset = nil }
            if devices[id]?.advancedPreset == name { devices[id]?.advancedPreset = nil }
        }
    }

    var activeGains: [Int]? { devices[active]?.current }

    func label(_ uid: String) -> String {
        guard let name = devices[uid]?.name else { return "Çıkış bulunamadı" }
        let matches = devices.keys.filter { devices[$0]?.name == name }.sorted()
        if matches.count > 1, let i = matches.firstIndex(of: uid) { return "\(name) (\(i + 1))" }
        return name
    }
}

// A preset is a snapshot, independent of device IDs and subsequent slider changes.
struct PresetLibrary {
    private(set) var entries: [String: [Int]] = [:]

    init(data: Data?) {
        if let data, let saved = try? JSONDecoder().decode([String: [Int]].self, from: data) {
            for (name, values) in saved { save(name, gains: values) }
        }
    }

    var names: [String] {
        entries.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func existingName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.keys.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    @discardableResult
    mutating func save(_ name: String, gains: [Int], replace: Bool = false) -> Bool {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 40, [6, 11].contains(gains.count) else { return false }
        let limit = gains.count == 6 ? 12 : 24
        guard gains.allSatisfy({ (-limit...limit).contains($0) }) else { return false }
        let existing = existingName(clean)
        guard existing == nil || replace else { return false }
        entries[existing ?? clean] = gains
        return true
    }

    mutating func remove(_ name: String) { entries.removeValue(forKey: name) }

    func load(_ name: String, into profiles: inout Profiles) {
        guard let gains = entries[name], !profiles.selected.isEmpty else { return }
        profiles.advanced = gains.count == 11
        profiles.gains = gains
        profiles.presetName = name
    }

    func selectedName(in profiles: Profiles) -> String? {
        guard let name = profiles.presetName, entries[name]?.count == profiles.gains.count else { return nil }
        return name
    }

    @discardableResult
    mutating func updateSelected(in profiles: Profiles) -> Bool {
        guard let name = selectedName(in: profiles) else { return false }
        return save(name, gains: profiles.gains, replace: true)
    }
}
