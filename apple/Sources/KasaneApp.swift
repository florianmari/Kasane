import SwiftUI

@main
struct KasaneApp: App {
    @State private var model = Model()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .frame(minWidth: 1040, minHeight: 700)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1320, height: 880)
    }
}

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
        // ⌘S works whether or not the sidebar, and the button in it, is on screen.
        .background {
            Button("Show or hide the sidebar", action: toggle)
                .keyboardShortcut("s", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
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

#if os(macOS)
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

/// The window's own surface: frosted desktop, tinted by the gradient being edited.
private struct Chrome: View {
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
