import SwiftUI
import Combine
import ServiceManagement

enum Language: String {
    case tr, en

    private static let english = Bundle.main.url(forResource: "en", withExtension: "lproj")
        .flatMap { Bundle(url: $0) }

    func text(_ key: String) -> String {
        guard self == .en else { return key }
        return Self.english?.localizedString(forKey: key, value: key, table: nil) ?? key
    }
}

final class Mixer: ObservableObject {
    static let labels = ["80 Hz", "250 Hz", "1 kHz", "4 kHz", "12 kHz", "Ön kazanç"]
    static let advancedLabels = ["32 Hz", "80 Hz", "140 Hz", "250 Hz", "500 Hz", "1 kHz",
                                 "2 kHz", "4 kHz", "8 kHz", "12 kHz", "Ön kazanç"]
    static let presets = [
        ("Düz", [0, 0, 0, 0, 0, 0]),
        ("Bas", [6, 3, 0, 0, 0, -7]),
        ("Vokal", [-2, -1, 3, 2, 0, -4]),
        ("Tiz", [0, 0, 0, 3, 5, -6])
    ]
    @Published var language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .tr {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    @Published var library = PresetLibrary(data: UserDefaults.standard.data(forKey: "customPresets")) {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(library.entries), forKey: "customPresets")
        }
    }
    private let audio = Audio()
    private var errorCode: Int32 = 0
    var localizedMessage: String? {
        guard let message else { return nil }
        return language.text(message) + (errorCode == 0 ? "" : " (\(errorCode))")
    }
    private var observing = false
    @Published var enabled = false {
        didSet { if enabled != oldValue { updateMonitor() } }
    }
    @Published var message: String?
    @Published var profiles = Profiles(data: UserDefaults.standard.data(forKey: "profiles")) {
        didSet {
            if profiles.devices != oldValue.devices {
                UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: "profiles")
            }
            if enabled && profiles.activeGains != oldValue.activeGains { apply() }
        }
    }
    @Published private(set) var connected: [String: String] = [:]
    private var monitor: AnyCancellable?
    @Published private(set) var requested = false

    init() {
        let defaults = UserDefaults.standard
        observing = audio.observeOutputs { [weak self] in self?.refresh() }
        let migrate = defaults.data(forKey: "profiles") == nil
        refresh()
        if migrate, !profiles.active.isEmpty,
           let gains = defaults.array(forKey: "gains") as? [Int],
           gains.count == Self.labels.count, gains.allSatisfy({ (-12...12).contains($0) }) {
            profiles.gains = gains
        }
        updateMonitor()
    }

    // No polling while idle unless Core Audio rejected the listeners.
    private func updateMonitor() {
        monitor = nil
        guard enabled || !observing else { return }
        monitor = Timer.publish(every: enabled ? 1 : 5, tolerance: 0.25, on: .main, in: .common)
            .autoconnect().sink { [weak self] _ in
                guard let self else { return }
                if !observing || !audio.routeValid() { refresh() }
            }
    }

    private func apply() {
        guard let gains = profiles.activeGains else { return }
        for (i, value) in (gains.count == 6 ? Profiles.expand(gains) : gains).enumerated() {
            audio.setBand(Int32(i), gain: Int32(value))
        }
    }

    func toggle(_ on: Bool) {
        requested = on
        errorCode = 0
        message = nil
        enabled = false
        audio.stop()
        if on { refresh() }
    }

    func refresh() {
        let uid = audio.outputUID
        let changed = uid != profiles.active
        if changed && enabled {
            audio.stop()
            enabled = false
        }
        let outputs = audio.outputs
        if changed || connected != outputs {
            connected = outputs
            var next = profiles
            next.refresh(outputs: outputs, current: uid)
            profiles = next
        }
        guard requested else { return }
        if uid.isEmpty {
            message = "Ses çıkışı bekleniyor."
            return
        }
        if enabled {
            if !audio.routeValid() {
                toggle(false)
                message = "Ses biçimi değişti veya desteklenmiyor. Tekrar açmayı dene."
            }
            return
        }
        message = audio.start()
        errorCode = audio.errorCode
        if message != nil { requested = false; return }
        guard audio.outputUID == uid else { audio.stop(); return }
        enabled = true
        apply()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let mixer = Mixer()
    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var statusUpdates: AnyCancellable?
    private let popover = NSPopover()

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.autosaveName = "MacEqualizer"
        item.isVisible = true
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(togglePopover)
        button.toolTip = "MacEqualizer"
        button.setAccessibilityLabel("MacEqualizer")
        statusUpdates = mixer.$enabled.removeDuplicates().sink { [weak button] enabled in
            let name = enabled ? "EqualizerTemplate" : "BypassTemplate"
            let image = NSImage(named: name) ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "MacEqualizer")
            image?.isTemplate = true
            image?.size = NSSize(width: 18, height: 18)
            button?.image = image
            button?.title = image == nil ? "EQ" : ""
        }
        popover.behavior = .transient
        popover.animates = false
        let panel = Panel(mixer: mixer, showWindow: { [weak self] in self?.showWindow() },
                          onResize: { [weak self] size in
            DispatchQueue.main.async {
                guard let self, self.popover.contentSize != size else { return }
                self.popover.contentSize = size
            }
        })
        let controller = NSHostingController(rootView: panel)
        controller.sizingOptions = []
        popover.contentViewController = controller
        popover.contentSize = controller.view.fittingSize
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installStatusItem()
        showWindow()
        // Start only on launch. Reopening a window must respect a manual bypass.
        mixer.toggle(true)
        if CommandLine.arguments.contains("--check-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, let item = self.statusItem, let button = item.button,
                      let bar = button.window else { return }
                let onScreen = NSScreen.screens.contains { $0.frame.intersects(bar.frame) }
                let report = "item=\(item.isVisible) onScreen=\(onScreen) frame=\(bar.frame) image=\(String(describing: button.image?.size)) panel=\(self.popover.contentSize)"
                FileHandle.standardError.write(Data(report.utf8))
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        mixer.toggle(false)
    }

    func showWindow() {
        popover.performClose(nil)
        if window == nil {
            let panel = Panel(mixer: mixer, onResize: { [weak self] size in
                DispatchQueue.main.async {
                    guard let window = self?.window, window.contentView?.frame.size != size else { return }
                    window.setContentSize(size)
                    if let screen = window.screen {
                        window.setFrame(window.constrainFrameRect(window.frame, to: screen), display: true)
                    }
                }
            })
            let content = NSHostingView(rootView: panel)
            content.sizingOptions = []
            let main = NSWindow(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                                styleMask: [.titled, .closable, .miniaturizable],
                                backing: .buffered, defer: false)
            main.contentView = content
            main.title = "MacEqualizer"
            main.isReleasedWhenClosed = false
            main.center()
            window = main
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@main
struct MacEqualizer: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Settings { EmptyView() }
    }
}

struct LoginOption: View {
    let language: Language
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?
    @State private var busy = false

    private func update(_ on: Bool) {
        busy = true
        error = nil
        Task { @MainActor in
            defer {
                status = SMAppService.mainApp.status
                busy = false
            }
            do {
                if on { try SMAppService.mainApp.register() }
                else { try await SMAppService.mainApp.unregister() }
            } catch {
                self.error = String((error as NSError).code)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(language.text("Mac’e girişte aç"), isOn: Binding(
                get: { status == .enabled || status == .requiresApproval }, set: update
            )).disabled(busy)
            if status == .requiresApproval {
                Button(language.text("Giriş Öğeleri’nde izin ver")) { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error { Text(language.text("Giriş ayarı değiştirilemedi.") + " (\(error))").foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
        .controlSize(.small)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }
}

struct CustomPresets: View {
    @ObservedObject var mixer: Mixer
    @State private var editing = false
    @State private var name = ""
    @State private var deleting: String?
    @FocusState private var focused: Bool
    private var language: Language { mixer.language }

    private func saveAs() {
        guard editing else { return }
        let duplicate = mixer.library.existingName(name) != nil
        if mixer.library.save(name, gains: mixer.profiles.gains, replace: duplicate) {
            mixer.profiles.presetName = mixer.library.existingName(name)
            editing = false
        }
    }

    var body: some View {
        let names = mixer.library.names
        let current = mixer.library.selectedName(in: mixer.profiles)
        let changed = current.map { mixer.library.entries[$0] != mixer.profiles.gains } ?? false
        HStack {
            if let deleting {
                Text("“\(deleting)”").lineLimit(1)
                Spacer()
                Button(language.text("Vazgeç")) { self.deleting = nil }
                Button(language.text("Sil"), role: .destructive) {
                    mixer.profiles.forgetPreset(deleting)
                    mixer.library.remove(deleting)
                    self.deleting = nil
                }
            } else if editing {
                let duplicate = mixer.library.existingName(name) != nil
                TextField(language.text("Ayar adı"), text: $name)
                    .focused($focused)
                    .onSubmit { saveAs() }
                    .onAppear { focused = true }
                    .onChange(of: name) { _, value in
                        if value.count > 40 { name = String(value.prefix(40)) }
                    }
                Button(language.text("Vazgeç")) { editing = false }
                Button(language.text(duplicate ? "Üzerine yaz" : "Kaydet"), action: saveAs)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Menu {
                    ForEach(names, id: \.self) { key in
                        let count = (mixer.library.entries[key]?.count ?? 1) - 1
                        Button {
                            var next = mixer.profiles
                            mixer.library.load(key, into: &next)
                            mixer.profiles = next
                        } label: {
                            Text("\(key) · \(count) \(language.text("bant"))")
                        }
                    }
                    Divider()
                    Menu(language.text("Kayıtlı ayarı sil")) {
                        ForEach(names, id: \.self) { key in
                            Button(key) { deleting = key }
                        }
                    }
                } label: {
                    Text((current ?? language.text("Ayarlarım")) + (changed ? " •" : "")).lineLimit(1)
                }.disabled(names.isEmpty)
                if current != nil {
                    Button(language.text("Kaydet")) {
                        mixer.library.updateSelected(in: mixer.profiles)
                    }.disabled(!changed).fixedSize()
                }
                Button(language.text("Farklı kaydet"), systemImage: "plus") {
                    name = ""
                    editing = true
                }.fixedSize()
            }
        }
        .controlSize(.small)
        .onChange(of: mixer.profiles.selected) { editing = false; deleting = nil }
    }
}

struct Panel: View {
    @ObservedObject var mixer: Mixer
    var showWindow: (() -> Void)?
    var onResize: ((CGSize) -> Void)?
    private var labels: [String] { mixer.profiles.advanced ? Mixer.advancedLabels : Mixer.labels }
    private var limit: Double { mixer.profiles.advanced ? 24 : 12 }
    private func presetGains(_ values: [Int]) -> [Int] {
        mixer.profiles.advanced ? Profiles.expand(values) : values
    }
    private var language: Language { mixer.language }
    private func gainBinding(_ index: Int) -> Binding<Double> {
        let mode = mixer.profiles.advanced
        return Binding(get: {
            guard mode == mixer.profiles.advanced else { return 0 }
            return Double(mixer.profiles.gains[index])
        }, set: { value in
            guard mode == mixer.profiles.advanced else { return }
            mixer.profiles.gains[index] = Int(value.rounded())
        })
    }
    private func deviceName(_ uid: String) -> String {
        let name = mixer.profiles.label(uid)
        return name == "Ses çıkışı" || uid.isEmpty ? language.text(name) : name
    }
    var body: some View {
        VStack(spacing: mixer.profiles.advanced ? 8 : 14) {
            HStack {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 38, height: 38)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("MacEqualizer").font(.title3.bold())
                    Text(deviceName(mixer.profiles.active)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Picker(language.text("Dil"), selection: $mixer.language) {
                    Text("Türkçe").tag(Language.tr)
                    Text("English").tag(Language.en)
                }
                .labelsHidden().fixedSize().controlSize(.small)
                .help(language.text("Dil"))
                Toggle(language.text("Ekolayzır"), isOn: Binding(get: { mixer.requested }, set: mixer.toggle))
                    .toggleStyle(.switch).labelsHidden()
            }
            if let message = mixer.localizedMessage {
                Text(message).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Picker(language.text("Profil"), selection: $mixer.profiles.selected) {
                ForEach(mixer.profiles.devices.keys.sorted(), id: \.self) { uid in
                    let suffix = uid == mixer.profiles.active ? " · " + language.text("Etkin çıkış") :
                        (mixer.connected[uid] == nil ? " · " + language.text("Bağlı değil") : "")
                    Text(deviceName(uid) + suffix).tag(uid)
                }
            }
            if mixer.profiles.selected != mixer.profiles.active {
                Text(language.text("Bu ayarlar seçilen cihaz ses çıkışı olduğunda uygulanır."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Toggle(language.text("Gelişmiş"), isOn: $mixer.profiles.advanced)
                    .disabled(mixer.profiles.selected.isEmpty)
                Spacer()
                Text("±\(Int(limit)) dB").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(Mixer.presets.indices, id: \.self) { i in
                    let preset = Mixer.presets[i]
                    Button {
                        mixer.profiles.presetName = nil
                        mixer.profiles.gains = presetGains(preset.1)
                    } label: {
                        Text(language.text(preset.0)).frame(maxWidth: .infinity).padding(.vertical, 5)
                            .background(mixer.profiles.gains == presetGains(preset.1) ? Color.accentColor : .secondary.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 7))
                            .foregroundStyle(mixer.profiles.gains == presetGains(preset.1) ? Color.white : .primary)
                    }.buttonStyle(.plain)
                }
            }
            .disabled(mixer.profiles.selected.isEmpty)
            CustomPresets(mixer: mixer).disabled(mixer.profiles.selected.isEmpty)
            ForEach(Array(labels.enumerated()), id: \.element) { i, label in
                if i == labels.count - 1 { Divider() }
                HStack {
                    Text(language.text(label)).frame(width: 71, alignment: .leading)
                    Slider(value: gainBinding(i), in: -limit...limit, step: 1)
                        .disabled(mixer.profiles.selected.isEmpty)
                        .accessibilityLabel(language.text(label))
                    Text(String(format: "%+d dB", mixer.profiles.gains[i]))
                        .monospacedDigit().frame(width: 52, alignment: .trailing)
                        .foregroundStyle(mixer.profiles.gains[i] == 0 ? Color.secondary : .primary)
                }
            }
            Divider()
            HStack {
                if let showWindow {
                    Button(language.text("Pencereyi aç"), systemImage: "macwindow", action: showWindow)
                } else {
                    LoginOption(language: language)
                }
                Spacer()
                Button(language.text("Sıfırla")) {
                    mixer.profiles.presetName = nil
                    mixer.profiles.gains = presetGains(Mixer.presets[0].1)
                }
                Button(language.text("Çıkış")) { mixer.toggle(false); NSApp.terminate(nil) }.keyboardShortcut("q")
            }.controlSize(.small)
        }
        .padding(18).frame(width: 375).fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize?($0) }
        .onAppear { mixer.refresh() }
    }
}
