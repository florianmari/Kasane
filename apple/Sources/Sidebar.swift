import SwiftUI

struct Sidebar: View {
    @Environment(Model.self) private var model
    /// Docked, as opposed to floating over the stage.
    let pinned: Bool
    let toggle: () -> Void

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            // The traffic lights sit at the start of this band; the button follows them.
            HStack {
                Button(action: toggle) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .help(pinned ? "Hide the sidebar (⌘S)" : "Keep the sidebar open (⌘S)")
                Spacer()
            }
            .padding(.leading, 94)
            .frame(height: Metrics.header)
            Picker("Section", selection: $model.showingColours) {
                Text("Presets").tag(false)
                Text("Colours").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, Metrics.inset)

            if model.showingColours {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search \(model.palette.count) colours", text: $model.search).textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(.white.opacity(0.07), in: .rect(cornerRadius: 8, style: .continuous))
                .padding(.horizontal, Metrics.inset)
            }

            ScrollView {
                LazyVStack(spacing: 5) {
                    if model.showingColours {
                        ForEach(matches, id: \.id) { color in
                            ColourRow(color: color)
                        }
                    } else {
                        ForEach(model.presets, id: \.name) { preset in
                            PresetRow(preset: preset)
                        }
                    }
                }
                .padding(.horizontal, Metrics.inset)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)
        }
    }

    private var matches: [PaletteColor] {
        let q = model.search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.palette }
        return model.palette.filter { "\($0.id) \($0.romaji) \($0.english) \($0.kanji) \($0.hex)".lowercased().contains(q) }
    }
}

/// A sidebar row: highlights on hover, stronger when selected.
private struct RowButton<Label: View>: View {
    var selected = false
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovered = false

    var body: some View {
        let plate = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            HStack(spacing: 10) { label }
                .padding(.horizontal, 8)
                .frame(height: 36)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white.opacity(selected ? 1 : hovered ? 0.94 : 0.86))
                .background {
                    if selected {
                        plate.fill(.white.opacity(0.13))
                            .overlay(plate.strokeBorder(.white.opacity(0.1)))
                            .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                    } else if hovered {
                        plate.fill(.white.opacity(0.07))
                    }
                }
                .contentShape(plate)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

private struct PresetRow: View {
    @Environment(Model.self) private var model
    let preset: Spec

    var body: some View {
        RowButton(selected: model.spec.name == preset.name) {
            withAnimation(.smooth(duration: 0.3)) { model.load(preset) }
        } label: {
            if let thumbnail = model.thumbnails[preset.name] {
                Image(decorative: thumbnail, scale: 2)
                    .resizable()
                    .frame(width: 40, height: 25)
                    .clipShape(.rect(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.12)))
            }
            Text(preset.name.replacingOccurrences(of: "-", with: " ").capitalized)
                .font(.system(size: 13))
            Spacer(minLength: 0)
            Text("\(preset.colors.count)")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.tertiary)
        }
    }
}

private struct ColourRow: View {
    @Environment(Model.self) private var model
    let color: PaletteColor

    var body: some View {
        RowButton {
            model.paint(color.id)
            model.status = "\(color.kanji) · \(color.romaji) · \(color.english)"
        } label: {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(gradient: color.hex))
                .frame(width: 22, height: 22)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.14)))
            Text(color.romaji)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(color.kanji)
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
        .help("\(color.english) · \(color.hex)")
    }
}
