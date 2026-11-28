import SwiftUI

/// The gradient itself, with the composer floating over the bottom.
struct Stage: View {
    @Environment(Model.self) private var model
    @Environment(\.compact) private var compact

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let preview = model.preview {
                // The gradient, blown up and blurred, lights the room behind the artwork.
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, minHeight: 0)
                    .blur(radius: 90, opaque: true)
                    .opacity(0.36)
                    .clipped()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 0) {
                header
                artwork
                    .padding(.horizontal, compact ? 16 : 40)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
                Composer()
                    .padding([.horizontal, .bottom], compact ? 8 : 18)
            }
        }
    }

    private var header: some View {
        // The gradient's name wins: if it does not fit, the size button drops to its icon.
        ViewThatFits(in: .horizontal) {
            header(namesSize: true)
            header(namesSize: false)
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .frame(height: Metrics.header)
    }

    private func header(namesSize: Bool) -> some View {
        HStack(spacing: 10) {
            if compact {
                Button("Presets and colours", systemImage: "square.stack") { model.panel = .library }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
            }
            Text(model.title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Text(model.status)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 12)
            OutputButtons(namesSize: namesSize).fixedSize()
        }
    }

    @ViewBuilder private var artwork: some View {
        if let preview = model.preview {
            Image(decorative: preview, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(.rect(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14)))
                .shadow(color: .black.opacity(0.28), radius: 30, y: 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Color.clear
        }
    }
}
