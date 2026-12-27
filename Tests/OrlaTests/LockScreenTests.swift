import AVFoundation
import Foundation
import Testing

@testable import Orla

struct LockScreenTests {
    // Hosted macOS VMs may have no hardware encoder with HEVC temporal layers.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["ORLA_DESKTOP_TESTS"] == "1"))
    func silentMain10Movie() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: file) }
        let poster = try await LockScreenMovie.prepare(fixture("loop.mp4"), at: file, minimumSeconds: 1)
        #expect(poster.starts(with: [137, 80, 78, 71]))
        let result = AVURLAsset(url: file)
        let (tracks, duration) = try await result.load(.tracks, .duration)
        #expect(duration.seconds >= 1)
        #expect(tracks.count == 1)
        let track = try #require(tracks.first)
        let descriptions = try await track.load(.formatDescriptions)
        let description = try #require(descriptions.first)
        #expect(description.mediaSubType == .hevc)
        let atoms = CMFormatDescriptionGetExtension(
            description, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms
        ) as? [String: Any]
        let config = try #require(atoms?["hvcC"] as? Data)
        #expect(config.count > 18)
        #expect(config[1] & 31 == 2)
        #expect(config[17] & 7 == 2)
        let encoded = try Data(contentsOf: file)
        #expect(encoded.range(of: Data("tscl".utf8)) != nil)
        #expect(encoded.range(of: Data("tsas".utf8)) != nil)
    }
}

private struct SampleStore {
    typealias Object = [String: Any]
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let index: URL
    let catalog: URL
    let store: AerialStore
    let original: Data

    init(reload: @escaping @Sendable () throws -> Void = {}) throws {
        store = AerialStore(root: root, folder: root.appending(path: "Orla"), reload: reload)
        index = root.appending(path: "Store/Index.plist")
        catalog = root.appending(path: "aerials/manifest/entries.json")
        for file in [index, catalog] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let old: Object = ["Type": "individual", "Desktop": ["test": "photo"], "Idle": ["test": "saver"]]
        let content: Object = [
            "SystemDefault": old, "AllSpacesAndDisplays": old, "extra": "unrelated",
            "Displays": ["primary": old],
            "Spaces": ["one": ["Default": old, "Displays": ["monitor": old]]]
        ]
        original = try PropertyListSerialization.data(fromPropertyList: content, format: .binary, options: 0)
        try original.write(to: index)
        try Data(#"{"assets":[{"id":"apple"}],"categories":[{"id":"other"}],"version":17}"#.utf8).write(to: catalog)
    }

    func apply() throws {
        try store.install(movie: fixture("loop.mp4"), png: Data([42]))
    }

    func readIndex() throws -> Object {
        try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: index), format: nil) as? Object)
    }

    func readCatalog() throws -> Object {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? Object)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}

extension LockScreenTests {
    @Test func reversibleInstallAndReplacement() throws {
        let sample = try SampleStore()
        defer { sample.remove() }
        try sample.apply()
        #expect(sample.store.installed)
        let first = try sample.readIndex()
        let shared = try #require(first["AllSpacesAndDisplays"] as? SampleStore.Object)
        #expect(shared["Type"] as? String == "linked")
        #expect(shared["Desktop"] == nil)
        #expect(first["extra"] as? String == "unrelated")
        let spaces = try #require(first["Spaces"] as? [String: SampleStore.Object])
        let displays = try #require(spaces["one"]?["Displays"] as? [String: SampleStore.Object])
        #expect(displays["monitor"]?["Type"] as? String == "linked")
        let linked = try #require(shared["Linked"] as? SampleStore.Object)
        let content = try #require(linked["Content"] as? SampleStore.Object)
        let options = try #require(content["EncodedOptionValues"] as? Data)
        let decoded = try #require(PropertyListSerialization.propertyList(from: options, format: nil) as? SampleStore.Object)
        #expect(decoded["values"] is SampleStore.Object)
        let choices = try #require(content["Choices"] as? [SampleStore.Object])
        let data = try #require(choices.first?["Configuration"] as? Data)
        let config = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
        let oldID = try #require(config["assetID"])
        let oldURL = sample.root.appending(path: "aerials/videos/\(oldID).mov")
        #expect(FileManager.default.fileExists(atPath: oldURL.path))
        try sample.apply()
        #expect(!FileManager.default.fileExists(atPath: oldURL.path))
        let assets = try #require(sample.readCatalog()["assets"] as? [SampleStore.Object])
        let categories = try #require(sample.readCatalog()["categories"] as? [SampleStore.Object])
        let groups = try #require(categories.last?["subcategories"] as? [SampleStore.Object])
        let groupID = try #require(groups.first?["id"] as? String)
        #expect(assets.last?["subcategories"] as? [String] == [groupID])
        #expect(categories.last?["representativeAssetID"] as? String == assets.last?["id"] as? String)
        #expect(assets.count == 2)
        #expect(assets.first?["id"] as? String == "apple")
        #expect(assets.last?["id"] as? String != oldID)
        try sample.store.restore()
        try sample.store.restore()
        #expect(!sample.store.installed)
        let previous = try #require(PropertyListSerialization.propertyList(from: sample.original, format: nil) as? NSDictionary)
        let restored = try sample.readIndex() as NSDictionary
        #expect(previous.isEqual(restored))
        let catalog = try sample.readCatalog()
        #expect(catalog["version"] as? Int == 17)
        #expect(catalog["assets"] as? [[String: String]] == [["id": "apple"]])
        #expect(catalog["categories"] as? [[String: String]] == [["id": "other"]])
    }

    @Test func keepNewSystemSelection() throws {
        let sample = try SampleStore()
        defer { sample.remove() }
        try sample.apply()
        var updated = try sample.readIndex()
        let changed = ["Type": "individual", "Desktop": ["test": "new"], "Idle": ["test": "other"]] as SampleStore.Object
        updated["AllSpacesAndDisplays"] = changed
        try PropertyListSerialization.data(fromPropertyList: updated, format: .binary, options: 0).write(to: sample.index)
        #expect(throws: LockScreenError.changed) { try sample.apply() }
        try sample.store.restore()
        let restored = try sample.readIndex()
        let shared = try #require(restored["AllSpacesAndDisplays"] as? NSDictionary)
        #expect(shared.isEqual(changed as NSDictionary))
    }

    @Test func failedRefreshRollsBack() throws {
        let sample = try SampleStore { throw LockScreenError.refresh }
        defer { sample.remove() }
        let catalog = try Data(contentsOf: sample.catalog)
        #expect(throws: LockScreenError.refresh) { try sample.apply() }
        #expect(!sample.store.installed)
        #expect(try Data(contentsOf: sample.index) == sample.original)
        #expect(try Data(contentsOf: sample.catalog) == catalog)
    }

    @Test func refuseUnknownStore() throws {
        let sample = try SampleStore()
        defer { sample.remove() }
        try Data("{}".utf8).write(to: sample.catalog)
        #expect(throws: LockScreenError.unavailable) { try sample.apply() }
        #expect(!sample.store.installed)
        #expect(try Data(contentsOf: sample.index) == sample.original)
    }
}
