import Foundation

struct Profiles: Codable, Equatable {
    struct Profile: Codable, Equatable {
        var name: String
        var gains = [0, 0, 0, 0, 0, 0]
        var advanced: Bool?
        var advancedGains: [Int]?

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

    var activeGains: [Int]? { devices[active]?.current }

    func label(_ uid: String) -> String {
        guard let name = devices[uid]?.name else { return "Çıkış bulunamadı" }
        let matches = devices.keys.filter { devices[$0]?.name == name }.sorted()
        if matches.count > 1, let i = matches.firstIndex(of: uid) { return "\(name) (\(i + 1))" }
        return name
    }
}
