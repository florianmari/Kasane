import SwiftUI

@main
struct KasaneApp: App {
    @State private var model = Model()
    #if os(macOS)
    @AppStorage("sidebarShown") private var sidebarShown = true
    #endif

    var body: some Scene {
        WindowGroup {
            #if os(macOS)
            ContentView()
                .environment(model)
                .frame(minWidth: 1040, minHeight: 700)
                .preferredColorScheme(.dark)
            #else
            PhoneView()
                .environment(model)
                .preferredColorScheme(.dark)
            #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1320, height: 880)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Install Command Line Tool…") { CommandLineTool.install() }
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save") { model.saveCommand() }
                    .keyboardShortcut("s")
                Button("Save As…") { model.saving = true }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .sidebar) {
                Button(sidebarShown ? "Hide Sidebar" : "Show Sidebar") {
                    withAnimation(Metrics.arrive) { sidebarShown.toggle() }
                }
                .keyboardShortcut("d")
            }
        }
        #endif
    }
}

#if os(macOS)
struct ContentView: View {
    @Environment(Model.self) private var model
    /// Docked beside the stage. Remembered between launches.
    @AppStorage("sidebarShown") private var docked = true
    /// Hidden, but floating over the stage while the pointer is at the left edge.
    @State private var peeking = false

    var body: some View {
        // One sidebar view for both states, so pinning the floating card does not swap views.
        let card = UnevenRoundedRectangle(bottomTrailingRadius: docked ? 0 : Metrics.window, topTrailingRadius: docked ? 0 : Metrics.window, style: .continuous)
        ZStack(alignment: .leading) {
            Stage()
                .clipShape(.rect(cornerRadius: Metrics.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Metrics.card, style: .continuous).strokeBorder(.white.opacity(0.1)))
                .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
                .padding(.leading, docked ? Metrics.sidebar : Metrics.inset)
                .padding(.trailing, Metrics.inspector)
                .padding(.vertical, Metrics.inset)

            // The colour panel is always there, so the gradient is never covered.
            Inspector()
                .frame(width: Metrics.inspector)
                .frame(maxWidth: .infinity, alignment: .trailing)

            if !docked {
                // Wider than the window's own resize margin, which swallows the first few points.
                Color.clear
                    .frame(width: 16)
                    .contentShape(.rect)
                    .onHover { inside in
                        if inside { withAnimation(.spring(response: 0.21, dampingFraction: 0.78)) { peeking = true } }
                    }
            }

            if docked || peeking {
                Sidebar(pinned: docked, toggle: toggle)
                    .frame(width: Metrics.sidebar)
                    .background { if !docked { Chrome(solid: true) } }
                    .clipShape(card)
                    .overlay(card.strokeBorder(.white.opacity(docked ? 0 : 0.1)))
                    .compositingGroup()
                    .shadow(color: .black.opacity(docked ? 0 : 0.14), radius: 24, y: 8)
                    // Floating, it stays out while the pointer is within this margin of its edge.
                    .padding(.trailing, docked ? 0 : 56)
                    .contentShape(.rect)
                    .onHover { inside in
                        if !inside, !docked { withAnimation(.timingCurve(0.67, 0.85, 0.73, 0.86, duration: 0.12)) { peeking = false } }
                    }
                    .transition(.move(edge: .leading))
            }
        }
        .background { Chrome() }
        .background { WindowLights(visible: docked || peeking) }
        // ⌘D in the View menu flips `docked` from outside this view.
        .onChange(of: docked) { peeking = false }
        .containerBackground(.ultraThinMaterial, for: .window)
        .ignoresSafeArea()
        .task(id: model.previewKey) { await model.refreshPreview() }
    }

    /// Docks or hides the sidebar; from the floating card, this pins it.
    private func toggle() {
        withAnimation(Metrics.arrive) {
            docked.toggle()
            peeking = false
        }
    }
}

/// Shows the window's close, minimise and zoom buttons only while the sidebar is out.
private struct WindowLights: NSViewRepresentable {
    let visible: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let visible = visible
        // The view has no window yet on its first update.
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            // An empty unified toolbar makes the title bar taller, which is what moves the
            // traffic lights down and in; there is no direct setting for their position.
            if window.toolbar == nil {
                window.toolbar = NSToolbar()
                window.toolbarStyle = .unified
                window.titlebarSeparatorStyle = .none
            }
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                guard let button = window.standardWindowButton(kind) else { continue }
                if visible { button.isHidden = false }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.16
                    button.animator().alphaValue = visible ? 1 : 0
                } completionHandler: {
                    // Faded out but still clickable otherwise.
                    if button.alphaValue == 0 { button.isHidden = true }
                }
            }
        }
    }
}
#endif

/// One set of proportions: a shape inside another takes the outer radius minus the inset.
enum Metrics {
    /// iPhone and iPad: touch-sized fields.
    #if os(iOS)
    static let phone = true
    #else
    static let phone = false
    #endif
    static let window: CGFloat = 18
    static let inset: CGFloat = 8
    static let card: CGFloat = window - inset
    static let sidebar: CGFloat = 236
    static let inspector: CGFloat = 292
    static let header: CGFloat = 52
    /// A quiet warm sand instead of system blue, for folders, sliders and toggles.
    /// Applied where needed, not app-wide: as a global tint it floods every glass button.
    static let accent = Color(red: 0.87, green: 0.77, blue: 0.66)
    /// Surfaces arrive without bounce.
    static let arrive = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22)
}

#if os(macOS)
/// The `kasane` command ships inside the app; this puts it on the PATH.
enum CommandLineTool {
    static let link = "/usr/local/bin/kasane"

    @MainActor static func install() {
        let alert = NSAlert()
        let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/kasane")
        guard FileManager.default.isExecutableFile(atPath: tool.path) else {
            alert.messageText = "This copy of Kasane has no command line tool inside it."
            alert.runModal()
            return
        }
        // /usr/local/bin belongs to root, so macOS asks for an administrator password.
        let quoted = tool.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"mkdir -p /usr/local/bin && ln -sf \" & quoted form of \"\(quoted)\" & \" \(link)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            // -128: the password prompt was cancelled.
            if error[NSAppleScript.errorNumber] as? Int == -128 { return }
            alert.alertStyle = .warning
            alert.messageText = "The command line tool was not installed."
            alert.informativeText = error[NSAppleScript.errorMessage] as? String ?? ""
        } else {
            alert.messageText = "The kasane command is installed."
            alert.informativeText = "Open Terminal and type kasane --help. It is a link at \(link) to this app, so install again if you move Kasane."
        }
        alert.runModal()
    }
}
#endif

extension EnvironmentValues {
    /// A phone-width window (an iPhone, or an iPad in a narrow split): the side panels become sheets.
    @Entry var compact = false
}

/// Drops a button's title when the window is phone-width; VoiceOver still reads it.
struct RoomyLabel: LabelStyle {
    @Environment(\.compact) private var narrow
    /// Set to decide here instead of by the window's width.
    var iconOnly: Bool?

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly ?? narrow {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration)
        }
    }
}

/// The window's own surface: frosted desktop, tinted by the gradient being edited.
struct Chrome: View {
    @Environment(Model.self) private var model
    /// The floating sidebar needs a ground of its own; the docked one shows the window's.
    var solid = false

    var body: some View {
        ZStack {
            if solid {
                Rectangle().fill(.regularMaterial)
            }
            LinearGradient(colors: model.spec.colors.map { Color(gradient: $0) }, startPoint: .top, endPoint: .bottom)
                .opacity(0.3)
                .animation(.smooth(duration: 0.6), value: model.spec.colors)
            Color.black.opacity(0.42)
        }
    }
}
