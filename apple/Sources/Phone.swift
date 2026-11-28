#if os(iOS)
import SwiftUI

/// iPhone and iPad, by the width of the window:
/// - phone width: the gradient full screen, the two side panels as sheets;
/// - a portrait iPad: the gradient beside one column that holds either panel;
/// - a landscape iPad: the Mac's three columns.
struct PhoneView: View {
    @Environment(Model.self) private var model
    /// Short enough that the artwork and the composer stay in view above the sheet.
    private static let sheet: CGFloat = 470

    var body: some View {
        GeometryReader { window in
            let sheets = window.size.width < 700
            let columns = window.size.width >= 1150
            Group {
                if sheets {
                    Stage()
                        // Make room, so what you change in the sheet shows in the gradient above it.
                        .safeAreaPadding(.bottom, model.panel == nil ? 0 : Self.sheet)
                        .animation(Metrics.arrive, value: model.panel)
                } else {
                    HStack(spacing: 0) {
                        if columns {
                            Sidebar(pinned: true, toggle: {})
                                .frame(width: 260)
                        }
                        Stage()
                            .clipShape(.rect(cornerRadius: Metrics.window, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Metrics.window, style: .continuous).strokeBorder(.white.opacity(0.1)))
                            .padding(.vertical, Metrics.inset)
                            .padding(.leading, columns ? 0 : Metrics.inset)
                        // One column: the library button and the colour dots choose what it shows.
                        if columns || model.panel != .library {
                            Inspector()
                                .frame(width: Metrics.inspector)
                        } else {
                            Sidebar(pinned: true, toggle: {})
                                .frame(width: Metrics.inspector)
                        }
                    }
                    .background { Chrome(solid: true).ignoresSafeArea() }
                }
            }
            .environment(\.compact, !columns)
            // Sheets only at phone width; wider, the same state picks the side column.
            .sheet(item: Binding(get: { sheets ? model.panel : nil }, set: { model.panel = $0 })) { panel in
                Group {
                    switch panel {
                    case .library: Sidebar(pinned: true, toggle: {})
                    case .colour: Inspector()
                    }
                }
                .environment(\.compact, true)
                .presentationDetents([.height(Self.sheet), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(Self.sheet)))
            }
        }
        .ignoresSafeArea(.keyboard)
        .background(.black)
        .task(id: model.previewKey) { await model.refreshPreview() }
    }
}
#endif
