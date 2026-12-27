import ServiceManagement
import SwiftUI

struct ControlPanel: View {
    @ObservedObject var wallpaper: Wallpaper
    let choose: () -> Void
    let close: () -> Void
    @State private var settings = false
    @State private var targeted = false

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 12) {
                if settings {
                    Button { settings = false } label: {
                        Image(systemName: "chevron.left").frame(width: 18, height: 22)
                    }.accessibilityLabel("Back")
                }
                Text(settings ? "Settings" : "Orla")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
                if !settings {
                    Button { settings = true } label: {
                        Image(systemName: "gearshape").frame(width: 22, height: 22)
                    }
                    .accessibilityLabel("Settings").help("Settings").keyboardShortcut(",")
                }
                Button { NSApp.terminate(nil) } label: {
                    Image(systemName: "power").frame(width: 22, height: 22)
                }
                .accessibilityLabel("Quit Orla").help("Quit Orla").keyboardShortcut("q")
            }
            .font(.system(size: 15, weight: .medium))
            .buttonStyle(.plain)

            if settings {
                SettingsView(wallpaper: wallpaper)
            } else {
                preview
                if let error = wallpaper.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                }
                controls
            }
        }
        .padding(16)
        .frame(width: 338)
        .fixedSize()
        .onExitCommand {
            if settings { settings = false } else { close() }
        }
        .onDisappear { settings = false }
    }

    private var preview: some View {
        ZStack(alignment: .bottomLeading) {
            if let poster = wallpaper.poster {
                GeometryReader { proxy in
                    Image(decorative: poster, scale: 1)
                        .resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(wallpaper.preferences.videoURL?.lastPathComponent ?? "")
                        .lineLimit(1).truncationMode(.middle).font(.headline)
                    Text(wallpaper.state.label).font(.callout).opacity(0.9)
                }.padding(13)
            } else {
                Horizon()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Drop a video here").font(.system(size: 16, weight: .semibold))
                    Text("MOV, MP4, or M4V").font(.callout).opacity(0.85)
                }.padding(15)
            }
            if targeted || wallpaper.loading {
                ZStack {
                    Color.black.opacity(0.58)
                    if targeted {
                        Label("Release to set wallpaper", systemImage: "arrow.down.to.line").font(.headline)
                    } else {
                        ProgressView().controlSize(.small).colorScheme(.dark)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(height: 156)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
            DropTarget(targeted: $targeted, choose: choose) { url in wallpaper.load(url) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
        .help("Click to choose a video or drop one here")
    }

    private var controls: some View {
        HStack(spacing: 9) {
            if wallpaper.poster != nil {
                Button(action: wallpaper.togglePause) {
                    Label(wallpaper.preferences.paused ? "Resume" : "Pause",
                          systemImage: wallpaper.preferences.paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(.borderedProminent)
                Button("Change…", action: choose).keyboardShortcut("o")
            } else {
                Button(action: choose) {
                    Label("Choose Video…", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .keyboardShortcut("o")
                .buttonStyle(.borderedProminent)
            }
            if wallpaper.preferences.videoURL != nil {
                Button(action: wallpaper.remove) {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel("Remove wallpaper")
                .help("Restore your Mac’s wallpaper and keep the video file")
            }
        }
        .controlSize(.large)
    }
}

private struct DropTarget: NSViewRepresentable {
    @Binding var targeted: Bool
    let choose: () -> Void
    let receive: (URL) -> Void

    func makeNSView(context: Context) -> VideoDropView { VideoDropView(frame: .zero) }

    func updateNSView(_ view: VideoDropView, context: Context) {
        view.clicked = choose
        view.received = receive
        view.highlight = { targeted = $0 }
    }
}

private struct SettingsView: View {
    @ObservedObject var wallpaper: Wallpaper
    @StateObject private var login = LoginItem()

    var body: some View {
        VStack(spacing: 13) {
            LabeledContent("Scaling") {
                Picker("Scaling", selection: $wallpaper.framing) {
                    Text("Fill").tag(Framing.fill)
                    Text("Fit").tag(Framing.fit)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 170)
            }
            Divider()
            option("Show on all displays", $wallpaper.allDisplays)
            option("Pause when desktop is hidden", $wallpaper.pauseWhenHidden)
            option("Pause in Low Power Mode", $wallpaper.pauseOnLowPower)
            option("Open at login", $login.enabled)
            if login.needsAttention {
                Button("Check Login Items in System Settings") {
                    SMAppService.openSystemSettingsLoginItems()
                }.buttonStyle(.link)
            }
            Divider()
            Text("Videos play without sound. Quit Orla to reveal your Mac’s original wallpaper.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.body)
    }

    private func option(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@MainActor
private final class LoginItem: ObservableObject {
    @Published private var status = SMAppService.mainApp.status
    @Published private var failed = false

    var needsAttention: Bool { status == .requiresApproval || failed }

    var enabled: Bool {
        get { status == .enabled || status == .requiresApproval }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
                failed = false
            } catch {
                failed = true
            }
            status = SMAppService.mainApp.status
        }
    }
}

private extension PlaybackState {
    var label: String {
        switch self {
        case .playing: "Playing on repeat"
        case .paused: "Paused"
        case .lowPower: "Waiting for Low Power Mode to end"
        case .hidden: "Waiting for the desktop to be visible"
        case .asleep: "Paused while Mac sleeps"
        }
    }
}
