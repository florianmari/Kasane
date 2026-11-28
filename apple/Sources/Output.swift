import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Top right of the stage: which canvas, and Export.
struct OutputButtons: View {
    @Environment(Model.self) private var model
    @Environment(\.compact) private var compact
    @State private var sizing = false
    @State private var exporting = false
    /// Off when the header is too narrow for the gradient's name and the size's name together.
    var namesSize = true

    var body: some View {
        @Bindable var model = model
        GlassEffectContainer {
            HStack(spacing: 8) {
                Button { sizing = true } label: {
                    Label {
                        Text(model.sizeTitle)
                        if !compact {
                            Text("\(model.size.width) × \(model.size.height)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    } icon: {
                        Image(systemName: Model.icon(for: model.sizeName))
                    }
                }
                .labelStyle(RoomyLabel(iconOnly: !namesSize))
                .buttonStyle(.glass)
                .help("Choose the canvas size")
                .popover(isPresented: $sizing, arrowEdge: .top) { SizePanel().presentationCompactAdaptation(.popover) }

                Button("Save", systemImage: "bookmark") { model.saving = true }
                    .labelStyle(RoomyLabel())
                    .buttonStyle(.glass)
                    .help("Keep this gradient in a collection (⌘S)")
                    .popover(isPresented: $model.saving, arrowEdge: .top) { SavePanel { model.saving = false }.presentationCompactAdaptation(.popover) }

                Button("Export", systemImage: "square.and.arrow.up") { exporting = true }
                    .labelStyle(RoomyLabel())
                    .buttonStyle(.glass)
                    .fontWeight(.semibold)
                    .keyboardShortcut("e", modifiers: .command)
                    .help("Export this gradient (⌘E)")
                    .popover(isPresented: $exporting, arrowEdge: .top) { ExportPanel { exporting = false }.presentationCompactAdaptation(.popover) }
            }
            .controlSize(compact ? .regular : .large)
            .font(compact ? .subheadline : nil)
            .buttonBorderShape(.capsule)
        }
    }
}

private struct SizePanel: View {
    @Environment(Model.self) private var model

    private static let groups: [(title: String, prefixes: [String])] = [
        ("iPhone", ["iphone"]),
        ("iPad", ["ipad"]),
        ("Mac", ["macbook", "imac", "studio", "pro-display"]),
    ]

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Self.groups, id: \.title) { group in
                        section(group.title, model.sizes.filter { size in group.prefixes.contains { size.name.hasPrefix($0) } })
                    }
                    section("Screens and social", model.sizes.filter { size in
                        !Self.groups.flatMap(\.prefixes).contains { size.name.hasPrefix($0) }
                    })
                }
                .padding(8)
            }
            Divider()
            HStack(spacing: 8) {
                Button {
                    model.sizeName = "custom"
                } label: {
                    Label("Custom", systemImage: model.sizeName == "custom" ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(.plain)
                Spacer()
                field("Width", $model.customWidth)
                Text("×").foregroundStyle(.secondary)
                field("Height", $model.customHeight)
            }
            .onChange(of: [model.customWidth, model.customHeight]) { model.sizeName = "custom" }
            .padding(12)
        }
        .frame(width: 320, height: 440)
    }

    private func field(_ title: String, _ value: Binding<Int>) -> some View {
        TextField(title, value: value, format: .number.grouping(.never))
            // The bordered style is a black box on iOS; this is the quiet capsule the other fields use.
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .frame(width: 76, height: Metrics.phone ? 34 : 26)
            .background(.white.opacity(0.1), in: .capsule)
    }

    @ViewBuilder private func section(_ title: String, _ sizes: [SizePreset]) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
        ForEach(sizes, id: \.name) { size in
            let selected = model.sizeName == size.name
            Button {
                model.sizeName = size.name
            } label: {
                HStack {
                    Text(Model.title(for: size.name))
                    Spacer()
                    Text("\(size.width) × \(size.height)").foregroundStyle(.secondary).monospacedDigit()
                    Image(systemName: "checkmark").opacity(selected ? 1 : 0)
                }
                .font(.system(size: 13))
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(.white.opacity(selected ? 0.12 : 0), in: .rect(cornerRadius: 7, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Save into a collection: a name, which collection, then Save (or Update for one you opened).
private struct SavePanel: View {
    @Environment(Model.self) private var model
    let close: () -> Void
    @State private var name = ""
    /// An existing collection's name, or empty for a new one.
    @State private var collection = ""
    @State private var fresh = "My Gradients"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.opened == nil ? "Save to a Collection" : "Saved Gradient").font(.headline)
            field("Name", $name)
            Picker("Collection", selection: $collection) {
                ForEach(model.collections) { Text($0.name).tag($0.name) }
                Text("New Collection…").tag("")
            }
            if collection.isEmpty { field("Collection name", $fresh) }
            HStack {
                if model.opened != nil {
                    Button("Save as New") { saveNew() }.buttonStyle(.glass)
                }
                Spacer()
                Button(model.opened == nil ? "Save" : "Update", systemImage: "bookmark.fill") {
                    if model.opened == nil { saveNew() } else { model.update(name: name); close() }
                }
                .buttonStyle(.glass)
                .fontWeight(.semibold)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(16)
        .frame(width: 300)
        .onAppear {
            name = model.title
            collection = model.opened?.deletingLastPathComponent().lastPathComponent ?? model.collections.first?.name ?? ""
        }
    }

    private func saveNew() {
        model.save(name: name, in: collection.isEmpty ? fresh : collection)
        close()
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: Metrics.phone ? 36 : 28)
            .background(.white.opacity(0.1), in: .capsule)
    }
}

/// Export in two choices: the format, then where it goes.
private struct ExportPanel: View {
    @Environment(Model.self) private var model
    let close: () -> Void
    #if os(iOS)
    /// The exported file, on its way to the share sheet.
    @State private var shared: URL?
    #endif

    private static let formats: [(format: Format, name: String, about: String)] = [
        (.png, "PNG", "Image, full quality"),
        (.jpg, "JPG", "Image, smaller file"),
        (.tiff, "TIFF", "Image, for print"),
        (.svg, "SVG", "Vector, scales freely"),
        (.css, "CSS", "Code for the web"),
        (.swift, "SwiftUI", "Code for Apple apps"),
        (.json, "JSON", "Kasane preset"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Export").font(.headline)
                Text("\(model.sizeTitle) · \(model.size.width) × \(model.size.height)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(Self.formats, id: \.name) { item in
                    let selected = model.format == item.format
                    let allowed = model.supports(item.format)
                    Button {
                        model.format = item.format
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.system(size: 13, weight: .semibold))
                            Text(item.about).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(.white.opacity(selected ? 0.16 : 0.06), in: .rect(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(selected ? 0.5 : 0)))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(!allowed)
                    .opacity(allowed ? 1 : 0.4)
                }
            }

            if !model.supports(.svg) {
                Text("Dither and grain cannot be written as SVG or code, so those formats are off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if model.format.isCode {
                    Button("Copy", systemImage: "doc.on.doc") {
                        copy()
                        close()
                    }
                    .buttonStyle(.glass)
                }
                Spacer()
                Button("Save…", systemImage: "arrow.down.circle") { save() }
                    .buttonStyle(.glass)
                    .fontWeight(.semibold)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .disabled(!model.supports(model.format))
        }
        .padding(16)
        .frame(width: 340)
        #if os(iOS)
        .sheet(isPresented: Binding(get: { shared != nil }, set: { if !$0 { shared = nil } })) {
            if let shared { ShareSheet(url: shared) }
        }
        #endif
    }

    private func copy() {
        do {
            let code = try exportCode(spec: model.spec, width: UInt32(model.size.width), height: UInt32(model.size.height), format: model.format)
            #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            #else
            UIPasteboard.general.string = code
            #endif
            model.status = "Copied as \(model.format.fileExtension.uppercased())"
        } catch {
            model.status = "Not copied: \(error.localizedDescription)"
        }
    }

    private func save() {
        let name = "\(model.spec.name)-\(model.size.width)x\(model.size.height).\(model.format.fileExtension)"
        #if os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        close()
        if panel.runModal() == .OK, let url = panel.url {
            model.export(to: url)
        }
        #else
        // No save panel here: write a temporary file and hand it to the share sheet (Photos, Files, AirDrop).
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        model.export(to: url) {
            model.status = ""
            shared = url
        }
        #endif
    }
}

#if os(iOS)
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
