import Foundation

enum LockScreenError: LocalizedError {
    case unsupported, unavailable, changed, settingsOpen, conversion, noTemporalLayers, refresh, recovery

    var errorDescription: String? {
        switch self {
        case .unsupported: "Lock Screen video is experimental and requires macOS 26 Tahoe."
        case .unavailable: "The wallpaper catalog is unavailable or has an unfamiliar format. No changes were applied."
        case .changed: "The Mac’s wallpaper settings changed. Turn off Lock Screen video before trying again."
        case .settingsOpen: "Close System Settings before updating the Lock Screen."
        case .conversion: "Couldn’t prepare a silent HEVC video for this Mac."
        case .noTemporalLayers: "This Mac’s encoder couldn’t create the video layers required for unlocking."
        case .refresh: "macOS couldn’t reload the wallpaper. Try again after signing in."
        case .recovery: "Couldn’t fully restore the wallpaper. Keep Orla installed and try turning this option off again."
        }
    }
}

/// Edits only the current user's Tahoe wallpaper data. No Apple asset is replaced.
/// The saved index is a source of previous selections, never written back wholesale.
struct AerialStore: Sendable {
    typealias Object = [String: Any]
    struct Entry: Codable, Equatable {
        let id: UUID
        let category: UUID

        init() {
            id = UUID()
            category = UUID()
        }
    }
    private struct Receipt: Codable {
        let originalIndex: Data
        var entries: [Entry]
    }

    let root: URL
    let folder: URL
    let reload: @Sendable () throws -> Void

    private var index: URL { root.appending(path: "Store/Index.plist") }
    private var manifest: URL { root.appending(path: "aerials/manifest/entries.json") }
    private var receipt: URL { folder.appending(path: "WallpaperBackup.plist") }
    var installed: Bool { FileManager.default.fileExists(atPath: receipt.path) }

    private func movie(_ entry: Entry) -> URL {
        root.appending(path: "aerials/videos/\(entry.id.uuidString).mov")
    }

    private func thumbnail(_ entry: Entry) -> URL {
        root.appending(path: "aerials/thumbnails/\(entry.id.uuidString).png")
    }

    private func readReceipt() throws -> Receipt {
        guard let record = try? PropertyListDecoder().decode(Receipt.self, from: Data(contentsOf: receipt)),
              !record.entries.isEmpty else { throw LockScreenError.recovery }
        return record
    }

    private func save(_ record: Receipt) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(record).write(to: receipt, options: .atomic)
    }

    private static func plist(_ data: Data) throws -> Object {
        guard let object = try PropertyListSerialization.propertyList(from: data, format: nil) as? Object
        else { throw LockScreenError.unavailable }
        return object
    }

    private static func encode(_ value: Object) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    private static func selection(_ entry: Entry) throws -> Object {
        let choice: Object = [
            "Provider": "com.apple.wallpaper.choice.aerials",
            "Configuration": try encode(["assetID": entry.id.uuidString]),
            "Files": [String]()
        ]
        let options = try encode(["values": Object()])
        let content: Object = ["Choices": [choice], "Shuffle": "$null", "EncodedOptionValues": options]
        let now = Date()
        let linked: Object = ["Content": content, "LastSet": now, "LastUse": now]
        return ["Type": "linked", "Linked": linked]
    }

    private static func owns(_ project: Object, entries: [Entry]) -> Bool {
        guard let content = project["Content"] as? Object, let choices = content["Choices"] as? [Object],
              choices.count == 1, let choice = choices.first,
              choice["Provider"] as? String == "com.apple.wallpaper.choice.aerials",
              let config = choice["Configuration"] as? Data,
              let id = try? plist(config)["assetID"] as? String
        else { return false }
        return entries.contains { $0.id.uuidString == id }
    }

    /// Walk only wallpaper scopes. Configuration payloads and unrelated keys stay opaque.
    private static func updateIndex(_ data: Data, record: Receipt, installing entry: Entry?) throws -> Data {
        let original = try plist(record.originalIndex)
        guard let fallback = original["SystemDefault"] as? Object else { throw LockScreenError.unavailable }
        let replacement = try entry.map(selection)
        var count = 0

        func visit(_ current: Object, previous: Object?) throws -> Object {
            var result = current
            if let type = current["Type"] as? String {
                let keys = type == "linked" ? ["Linked"] : ["Desktop", "Idle"]
                guard ["linked", "individual"].contains(type),
                      keys.allSatisfy({ current[$0] is Object }) else { throw LockScreenError.unavailable }
                count += 1
                let owned = keys.filter { owns(current[$0] as? Object ?? [:], entries: record.entries) }
                if let replacement {
                    // A new video may only supersede our own active selection.
                    guard record.entries.isEmpty || owned.count == keys.count else { throw LockScreenError.changed }
                    for key in keys { result[key] = nil }
                    result.merge(replacement) { _, new in new }
                } else if !owned.isEmpty {
                    let saved = previous ?? fallback
                    if owned.count == keys.count {
                        for key in ["Type", "Desktop", "Idle", "Linked"] { result[key] = saved[key] }
                    } else {
                        // A person can unlink the two roles and change just one of them.
                        for key in owned {
                            guard let old = saved[key] ?? saved["Linked"] else { throw LockScreenError.recovery }
                            result[key] = old
                        }
                    }
                }
            }
            for key in ["SystemDefault", "AllSpacesAndDisplays", "Default", "Spaces", "Displays"] {
                guard let child = current[key] as? Object else { continue }
                let old = previous?[key] as? Object
                if key == "Spaces" || key == "Displays" {
                    var children = child
                    for (id, value) in child {
                        if let scope = value as? Object {
                            children[id] = try visit(scope, previous: old?[id] as? Object)
                        }
                    }
                    result[key] = children
                } else {
                    result[key] = try visit(child, previous: old)
                }
            }
            return result
        }

        let current = try plist(data)
        guard current["SystemDefault"] is Object else { throw LockScreenError.unavailable }
        let updated = try visit(current, previous: original)
        guard count > 0 else { throw LockScreenError.unavailable }
        return try encode(updated)
    }

    private func updateManifest(_ data: Data, removing old: [Entry], adding entry: Entry?) throws -> Data {
        guard var json = try JSONSerialization.jsonObject(with: data) as? Object,
              var assets = json["assets"] as? [Object], var categories = json["categories"] as? [Object]
        else { throw LockScreenError.unavailable }
        let oldIDs = Set(old.map { $0.id.uuidString })
        let categoryIDs = Set(old.map { $0.category.uuidString })
        assets.removeAll { oldIDs.contains($0["id"] as? String ?? "") }
        categories.removeAll { categoryIDs.contains($0["id"] as? String ?? "") }
        if let entry {
            let id = entry.id.uuidString
            let category = entry.category.uuidString
            let group = UUID().uuidString
            let image = thumbnail(entry).absoluteString
            let video = movie(entry).absoluteString
            let subcategory: Object = [
                "id": group, "localizedNameKey": "Orla", "localizedDescriptionKey": "Orla",
                "previewImage": image, "preferredOrder": 0, "representativeAssetID": id
            ]
            categories.append([
                "id": category, "localizedNameKey": "Orla", "localizedDescriptionKey": "Orla",
                "previewImage": image, "preferredOrder": categories.count, "representativeAssetID": id,
                "subcategories": [subcategory]
            ])
            assets.append([
                "id": id, "categories": [category], "subcategories": [group],
                "localizedNameKey": "Orla", "accessibilityLabel": "Orla",
                "shotID": "Orla-\(id)", "pointsOfInterest": Object(), "previewImage": image,
                "includeInShuffle": false, "showInTopLevel": true, "preferredOrder": 0,
                "url-4K-SDR-240FPS": video
            ])
        }
        json["assets"] = assets
        json["categories"] = categories
        return try JSONSerialization.data(withJSONObject: json, options: [.withoutEscapingSlashes])
    }

    func install(movie source: URL, png: Data) throws {
        let id = Entry()
        try change(adding: id) {
            let files = FileManager.default
            try files.createDirectory(at: movie(id).deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.createDirectory(at: thumbnail(id).deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: source, to: movie(id))
            try png.write(to: thumbnail(id), options: .withoutOverwriting)
            for file in [movie(id), thumbnail(id)] {
                try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
        }
    }

    func restore() throws {
        if installed { try change(adding: nil) {} }
    }

    private func change(adding entry: Entry?, prepare: () throws -> Void) throws {
        let before = try Data(contentsOf: index)
        let catalog = try Data(contentsOf: manifest)
        let record = installed ? try readReceipt() : Receipt(originalIndex: before, entries: [])
        let updated = try Self.updateIndex(before, record: record, installing: entry)
        let updatedCatalog = try updateManifest(catalog, removing: record.entries, adding: entry)
        let files = FileManager.default
        if let entry {
            guard !files.fileExists(atPath: movie(entry).path), !files.fileExists(atPath: thumbnail(entry).path)
            else { throw LockScreenError.changed }
            // A crash between the two writes must still leave a way to undo either one.
            try save(Receipt(originalIndex: record.originalIndex, entries: record.entries + [entry]))
        }
        var wroteCatalog = false
        var wroteIndex = false
        do {
            try prepare()
            guard try Data(contentsOf: manifest) == catalog else { throw LockScreenError.changed }
            try updatedCatalog.write(to: manifest, options: .atomic)
            wroteCatalog = true
            guard try Data(contentsOf: index) == before else { throw LockScreenError.changed }
            try updated.write(to: index, options: .atomic)
            wroteIndex = true
            try reload()
        } catch {
            do {
                if wroteIndex {
                    guard try Data(contentsOf: index) == updated else { throw LockScreenError.recovery }
                    try before.write(to: index, options: .atomic)
                }
                if wroteCatalog {
                    guard try Data(contentsOf: manifest) == updatedCatalog else { throw LockScreenError.recovery }
                    try catalog.write(to: manifest, options: .atomic)
                }
                if let entry {
                    try clean(entry)
                    if record.entries.isEmpty { try files.removeItem(at: receipt) }
                    else { try save(record) }
                }
            } catch { throw LockScreenError.recovery }
            throw error
        }
        for old in record.entries { try clean(old) }
        if let entry { try save(Receipt(originalIndex: record.originalIndex, entries: [entry])) }
        else { try files.removeItem(at: receipt) }
    }

    private func clean(_ entry: Entry) throws {
        for url in [movie(entry), thumbnail(entry)] where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
