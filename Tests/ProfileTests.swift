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
        var library = PresetLibrary(data: nil)
        let advanced = reloaded.gains
        precondition(library.save("  Gece 🎧  ", gains: advanced))
        precondition(!library.save("gece 🎧", gains: [1, 2, 3, 4, 5, -6]))
        precondition(!library.save("  ", gains: advanced))
        precondition(!library.save("Invalid", gains: [0]))
        precondition(!library.save("Clipped", gains: [0, 0, 0, 0, 0, 13]))
        reloaded.gains[0] = 0
        let original = reloaded.activeGains
        reloaded.selected = "b"
        let simple = reloaded.gains
        precondition(library.save("Voice", gains: simple))
        var decoded = PresetLibrary(data: try JSONEncoder().encode(library.entries))
        decoded.load("Gece 🎧", into: &reloaded)
        precondition(reloaded.advanced && reloaded.gains == advanced && reloaded.activeGains == original)
        decoded.load("Voice", into: &reloaded)
        precondition(!reloaded.advanced && reloaded.gains == simple)
        precondition(decoded.save("VOICE", gains: advanced, replace: true))
        precondition(decoded.names.count == 2 && decoded.entries["Voice"] == advanced)
        decoded.remove("Voice")
        precondition(decoded.names == ["Gece 🎧"] && reloaded.gains == simple)
        decoded.load("Gece 🎧", into: &reloaded)
        reloaded.gains[0] = 9
        precondition(decoded.entries["Gece 🎧"]?[0] == 24)
        precondition(decoded.updateSelected(in: reloaded))
        precondition(decoded.entries["Gece 🎧"]?[0] == 9 && decoded.names.count == 1)
        reloaded.advanced = false
        precondition(!decoded.updateSelected(in: reloaded))
        reloaded.advanced = true
        let afterSave = try JSONEncoder().encode(reloaded)
        var restarted = Profiles(data: afterSave)
        restarted.refresh(outputs: outputs, current: "b")
        precondition(decoded.selectedName(in: restarted) == "Gece 🎧")
        restarted.selected = "a"
        precondition(!decoded.updateSelected(in: restarted))
        restarted.forgetPreset("Gece 🎧")
        restarted.selected = "b"
        precondition(!decoded.updateSelected(in: restarted))
        print("One-click save, selection persistence and stale selection protection passed")
        print("Custom preset persistence, validation, overwrite, deletion and device isolation passed")
        print("Advanced mode migration and independent settings passed")
        print("Profile switching, offline edits, duplicate names and persistence passed")
    }
}
