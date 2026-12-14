import AppKit
import KilterCore
import SwiftUI

final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let root = SettingsView()
                .environmentObject(AppSettings.shared)
                .environmentObject(PermissionState.shared)
                .environmentObject(HotKeyManager.shared)
                .environmentObject(ShortcutRecorder.shared)
            let w = NSWindow(contentViewController: NSHostingController(rootView: root))
            w.title = L("Kilter Settings")
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        App.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        ShortcutRecorder.shared.stop()
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label(L("General"), systemImage: "gearshape") }
            ShortcutSettingsView()
                .tabItem { Label(L("Shortcuts"), systemImage: "keyboard") }
        }
        .padding(20)
        .frame(width: 560, height: 600)
    }
}

// MARK: - General

private struct GeneralSettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var permission: PermissionState

    var body: some View {
        Form {
            Section {
                if permission.isTrusted {
                    Label(L("Accessibility access is granted. Kilter can move windows."), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(L("Kilter does not have permission to move windows yet."), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(L("Open System Settings → Privacy & Security → Accessibility and turn on Kilter."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button(L("Open Accessibility Settings")) {
                            Accessibility.requestAccess()
                            Accessibility.openSystemSettings()
                        }
                    }
                }
            }

            Section(L("Windows")) {
                HStack {
                    Text(L("Gap between windows"))
                    Slider(value: $settings.gap, in: 0...32, step: 2)
                    Text(verbatim: "\(Int(settings.gap)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                Picker(L("Pressing a half shortcut again"), selection: $settings.repeatBehavior) {
                    ForEach(RepeatBehavior.allCases, id: \.self) { Text(L($0.title)).tag($0) }
                }
                Text(repeatHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(L("Multiple displays")) {
                Toggle(L("Save the layout for each display setup automatically"), isOn: $settings.autoSaveLayouts)
                Toggle(L("Restore the layout when a monitor is connected or disconnected"), isOn: $settings.autoRestoreLayouts)
                Text(L("At a desk with two monitors, for example, windows go back to where they were the last time those monitors were connected."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(L("Show Display Numbers")) { HUD.identifyDisplays() }
            }

            Section(L("Startup")) {
                Toggle(L("Launch Kilter at login"), isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.launchAtLogin = $0 }
                ))
                if settings.launchAtLoginNeedsApproval {
                    Text(L("macOS asks you to confirm this in System Settings → General → Login Items."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var repeatHelp: String {
        switch settings.repeatBehavior {
        case .cycleSizes:
            return L("⌃⌥← again and again: half → two thirds → one third.")
        case .moveAcrossDisplays:
            return L("A window on the left half moves to the right half of the display on the left when you press ⌃⌥← again (the same goes for right, up and down).")
        case .nothing:
            return L("Every press sets the half.")
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutSettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var hotKeys: HotKeyManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                ForEach(ActionGroup.allCases, id: \.self) { group in
                    Section(L(group.title)) {
                        ForEach(WindowAction.allCases.filter { $0.group == group }, id: \.self) { action in
                            HStack {
                                Text(L(action.title))
                                if hotKeys.failed.contains(action) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                        .help(L("Another app or the system already uses this shortcut."))
                                }
                                Spacer()
                                ShortcutField(action: action)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Text(L("Click a shortcut and press the new combination. Esc cancels, ⌫ clears."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L("Restore Defaults")) { settings.resetShortcuts() }
            }
        }
    }
}

private struct ShortcutField: View {
    let action: WindowAction
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var recorder: ShortcutRecorder

    var body: some View {
        let isRecording = recorder.recording == action
        let shortcut = settings.shortcut(for: action)
        HStack(spacing: 4) {
            Button {
                isRecording ? recorder.stop() : recorder.start(action)
            } label: {
                Text(isRecording ? L("Press shortcut…") : (shortcut.map(KeyNames.display) ?? L("None")))
                    .frame(minWidth: 120)
                    .foregroundStyle(isRecording ? Color.accentColor : (shortcut == nil ? Color.secondary : Color.primary))
            }
            Button {
                settings.setShortcut(nil, for: action)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .opacity(shortcut == nil ? 0 : 1)
            .disabled(shortcut == nil)
            .help(L("Remove shortcut"))
        }
    }
}

/// Records the next key combination while the Settings window is active.
final class ShortcutRecorder: ObservableObject {
    static let shared = ShortcutRecorder()
    @Published private(set) var recording: WindowAction?
    private var monitor: Any?

    func start(_ action: WindowAction) {
        stop()
        recording = action
        HotKeyManager.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording != nil {
            recording = nil
            HotKeyManager.shared.resume()
        }
    }

    private func handle(_ event: NSEvent) {
        guard let action = recording else { return }
        let keyCode = UInt32(event.keyCode)
        let modifiers = KeyNames.carbonModifiers(from: event.modifierFlags)

        if modifiers == 0 && keyCode == KeyCode.escape { return stop() }
        if modifiers == 0 && (keyCode == KeyCode.delete || keyCode == KeyCode.forwardDelete) {
            AppSettings.shared.setShortcut(nil, for: action)
            return stop()
        }
        let hasRealModifier = modifiers & (Shortcut.control | Shortcut.option | Shortcut.command) != 0
        guard hasRealModifier || KeyCode.functionKeys.contains(keyCode) else {
            NSSound.beep() // a bare letter, or ⇧ + letter, would get in the way of typing
            return
        }
        AppSettings.shared.setShortcut(Shortcut(keyCode: keyCode, modifiers: modifiers), for: action)
        stop()
    }
}
