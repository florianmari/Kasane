import SwiftUI

/// The right-hand panel: the colour picker for the selected stop, beside the gradient rather than over it.
struct Inspector: View {
    @Environment(Model.self) private var model
    @Environment(\.compact) private var compact

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    ColourPicker()
                    Text("Traditional colours are in the \(compact ? "library" : "left sidebar") under Colours.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()

                // As a Mac inspector does it: plain push buttons, the explanation in the tooltip.
                HStack(spacing: 8) {
                    Button { model.makeMono() } label: {
                        Text("Make Shades").frame(maxWidth: .infinity)
                    }
                    .help("Rebuild the gradient as five tones of this colour, from light to dark")
                    Button { model.removeStop() } label: {
                        Text("Remove").frame(maxWidth: .infinity)
                    }
                    .disabled(model.spec.colors.count <= 2)
                    .help(model.spec.colors.count <= 2 ? "A gradient needs at least two colours" : "Take this colour out of the gradient")
                }
                #if os(macOS)
                .controlSize(.large)
                #else
                .buttonStyle(.bordered)
                .tint(.white)
                .lineLimit(1)
                .font(.subheadline)
                #endif
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.never)
    }
}
