import Foundation

@main
struct ProfileTests {
    static func main() throws {
        var profiles = Profiles(data: nil)
        let outputs = ["a": "USB", "b": "USB"]
        profiles.refresh(outputs: outputs, current: "a")
        precondition(profiles.label("a") != profiles.label("b"))
        profiles.gains = [6, 3, 0, 0, 0, -7]
        profiles.selected = "b"
        profiles.gains[3] = -4
        precondition(profiles.activeGains == [6, 3, 0, 0, 0, -7])
        profiles.refresh(outputs: ["b": "USB"], current: "b")
        precondition(profiles.activeGains == [0, 0, 0, -4, 0, 0])
        profiles.selected = "a"
        profiles.gains[0] = 5
        profiles.refresh(outputs: [:], current: "")
        precondition(profiles.activeGains == nil)
        let saved = try JSONEncoder().encode(profiles)
        var restored = Profiles(data: saved)
        restored.refresh(outputs: ["a": "Headphones"], current: "a")
        precondition(restored.selected == "a" && restored.activeGains == [5, 3, 0, 0, 0, -7])
        restored.refresh(outputs: outputs, current: "b")
        precondition(restored.selected == "b" && restored.activeGains?[3] == -4)
        restored.refresh(outputs: ["c": "USB"], current: "c")
        precondition(restored.activeGains == Array(repeating: 0, count: 6))
        restored.refresh(outputs: outputs, current: "a")
        restored.advanced = true
        precondition(restored.gains == [0, 5, 0, 3, 0, 0, 0, 0, 0, 0, -7])
        restored.gains[0] = 24
        restored.gains[10] = -24
        restored.advanced = false
        precondition(restored.gains == [5, 3, 0, 0, 0, -7])
        restored.advanced = true
        var reloaded = Profiles(data: try JSONEncoder().encode(restored))
        reloaded.refresh(outputs: outputs, current: "b")
        precondition(!reloaded.advanced && reloaded.gains.count == 6)
        reloaded.refresh(outputs: outputs, current: "a")
        precondition(reloaded.advanced && reloaded.gains[0] == 24 && reloaded.gains[10] == -24)
        print("Advanced mode migration and independent settings passed")
        print("Profile switching, offline edits, duplicate names and persistence passed")
    }
}
