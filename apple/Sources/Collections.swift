import CoreGraphics
import Foundation

/// A gradient kept in a collection: one Kasane JSON preset file.
struct Saved: Identifiable {
    let url: URL
    let spec: Spec
    let thumbnail: CGImage?
    var id: URL { url }
}

/// A named group of saved gradients: one folder on disk.
struct Collection: Identifiable {
    let url: URL
    let gradients: [Saved]
    var name: String { url.lastPathComponent }
    var id: URL { url }
}

/// Collections are plain folders of preset files, so `kasane render --spec` reads them too.
enum Shelf {
    static let root = URL.applicationSupportDirectory.appending(path: "Kasane/Collections")

    /// Collections by name, each with its gradients oldest first.
    static func load() -> [Collection] {
        let files = FileManager.default
        let folders = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        return folders
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { folder in
                let made = { (url: URL) in (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
                let items = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
                let gradients = items.filter { $0.pathExtension == "json" }.sorted { made($0) < made($1) }.compactMap { url -> Saved? in
                    // A file that is not a preset is left alone and not shown.
                    guard let text = try? String(contentsOf: url, encoding: .utf8), let spec = try? specFromJson(json: text) else { return nil }
                    return Saved(url: url, spec: spec, thumbnail: Engine.image(spec, width: 96, height: 60))
                }
                return Collection(url: folder, gradients: gradients)
            }
    }

    /// The folder for a collection name, or nil if nothing usable is left of the name.
    static func folder(named name: String) -> URL? {
        // A name is one folder: no path separators, and not hidden.
        let clean = name.replacing(/[\/:]/, with: "-").trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".")))
        return clean.isEmpty ? nil : root.appending(path: clean, directoryHint: .isDirectory)
    }

    static func write(_ spec: Spec, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try exportFile(spec: spec, width: 1, height: 1, format: .json, path: url.path)
    }
}
