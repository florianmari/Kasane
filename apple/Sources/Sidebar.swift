import SwiftUI

struct Sidebar: View {
    @Environment(Model.self) private var model
    /// Docked, as opposed to floating over the stage.
    let pinned: Bool
    let toggle: () -> Void
    @State private var naming = false
    @State private var newName = ""
    /// The collection waiting for its delete confirmation.
    @State private var doomed: Collection?

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            #if os(macOS)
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
            #else
            Spacer().frame(height: 12)
            #endif

            GlassSegments(options: [(Model.Tab.presets, "Presets"), (.colours, "Colours"), (.saved, "Saved")], selection: $model.tab, fills: true)
                .padding(.horizontal, Metrics.inset)

            if model.tab == .colours {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search \(model.palette.count) colours", text: $model.search).textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(.white.opacity(0.07), in: .capsule)
                .padding(.horizontal, Metrics.inset)
            }

            ScrollView {
                LazyVStack(spacing: 5) {
                    if model.tab == .saved { saved }
                    ForEach(model.tab == .saved ? [] : model.families, id: \.id) { family in
                        if model.tab == .colours {
                            let colors = matches(in: family)
                            // While searching, every folder with a match is open.
                            if !colors.isEmpty {
                                Folder(key: "colours/\(family.id)", title: family.title, count: colors.count, forcedOpen: searching) {
                                    ForEach(colors, id: \.id) { ColourRow(color: $0) }
                                }
                            }
                        } else {
                            let presets = model.presets.filter { $0.family == family.id }
                            Folder(key: "presets/\(family.id)", title: family.title, count: presets.count, forcedOpen: false) {
                                ForEach(presets, id: \.name) { PresetRow(preset: $0) }
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.inset)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)
        }
        .alert("New Collection", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Create") { model.newCollection(newName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete “\(doomed?.name ?? "")” and the \(doomed?.gradients.count ?? 0) gradients in it?",
                            isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
            Button("Delete Collection", role: .destructive) {
                if let doomed { model.delete(doomed.url) }
            }
        }
    }

    /// Your collections: a folder each, then the row that makes a new one.
    @ViewBuilder private var saved: some View {
        if model.collections.isEmpty {
            Text("Nothing saved yet. Press Save above the gradient to keep it in a collection.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
        ForEach(model.collections) { collection in
            Folder(key: "saved/\(collection.name)", title: collection.name, count: collection.gradients.count, forcedOpen: false, delete: { doomed = collection }) {
                ForEach(collection.gradients) { SavedRow(saved: $0) }
            }
        }
        RowButton {
            newName = ""
            naming = true
        } label: {
            Image(systemName: "plus").font(.system(size: 13)).foregroundStyle(Metrics.accent).frame(width: 22)
            Text("New Collection").font(.system(size: 13))
        }
    }

    private var searching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }

    private func matches(in family: Family) -> [PaletteColor] {
        let q = model.search.trimmingCharacters(in: .whitespaces).lowercased()
        return model.palette.filter { color in
            color.family == family.id && (q.isEmpty || "\(color.id) \(color.name) \(color.english) \(color.native) \(color.hex)".lowercased().contains(q))
        }
    }
}

/// A rounded glass selector: the chosen segment is a lighter capsule that slides between options.
struct GlassSegments<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Stretch to the available width, each segment equal.
    var fills = false
    /// Inside a bar that is already glass, draw a plain track instead of glass on glass.
    var onGlass = false
    @Namespace private var thumb
    @Environment(\.compact) private var compact

    var body: some View {
        let track = HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.7))
                        .padding(.horizontal, fills ? 4 : compact ? 10 : 14)
                        .frame(maxWidth: fills ? .infinity : nil)
                        .frame(height: 26)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(.white.opacity(0.18))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                                    .shadow(color: .black.opacity(0.14), radius: 4, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        if onGlass {
            track.background(.white.opacity(0.07), in: .capsule)
        } else {
            track.glassEffect(.regular, in: .capsule)
        }
    }
}

/// A collapsible group of rows: a family of presets or colours.
private struct Folder<Rows: View>: View {
    @Environment(Model.self) private var model
    let key: String
    let title: String
    let count: Int
    let forcedOpen: Bool
    /// Set for your own collections: adds Delete to the folder's menu.
    var delete: (() -> Void)?
    @ViewBuilder let rows: Rows

    var body: some View {
        let open = forcedOpen || !model.closedFolders.contains(key)
        RowButton {
            withAnimation(Metrics.arrive) {
                if model.closedFolders.contains(key) { model.closedFolders.remove(key) } else { model.closedFolders.insert(key) }
            }
        } label: {
            Image(systemName: open ? "folder.fill" : "folder")
                .font(.system(size: 14))
                .foregroundStyle(Metrics.accent)
                .frame(width: 22)
            Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(open ? 90 : 0))
            Spacer(minLength: 0)
            Text("\(count)")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.tertiary)
                .fixedSize()
        }
        .contextMenu {
            if let delete { Button("Delete Collection…", systemImage: "trash", role: .destructive, action: delete) }
        }
        if open {
            rows
        }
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

private struct SavedRow: View {
    @Environment(Model.self) private var model
    let saved: Saved

    var body: some View {
        RowButton(selected: model.opened == saved.url) {
            withAnimation(.smooth(duration: 0.3)) { model.open(saved) }
        } label: {
            if let thumbnail = saved.thumbnail {
                Image(decorative: thumbnail, scale: 2)
                    .resizable()
                    .frame(width: 40, height: 25)
                    .clipShape(.rect(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.12)))
            }
            Text(saved.spec.name)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) { model.delete(saved.url) }
        }
    }
}

private struct ColourRow: View {
    @Environment(Model.self) private var model
    let color: PaletteColor

    var body: some View {
        RowButton {
            model.paint(color.id)
            model.status = [color.native, color.name, color.english].filter { !$0.isEmpty }.joined(separator: " · ")
        } label: {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(gradient: color.hex))
                .frame(width: 22, height: 22)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.14)))
            Text(color.name)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(color.native)
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
        .help([color.english, color.hex].filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
