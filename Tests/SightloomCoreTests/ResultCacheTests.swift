import Foundation
import Testing
@testable import SightloomCore

@Test func cacheRoundTripAndClear() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("sightloom-cache-tests", isDirectory: true)
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let cache = try ResultCache(directory: directory, maximumBytes: 20_000)
    let key = ResultCache.makeKey(imageHash: "image", tool: "describe_image", parameters: ["detail": "standard"])
    #expect(await cache.markdown(for: key) == nil)

    await cache.store("cached markdown", for: key)
    #expect(await cache.markdown(for: key) == "cached markdown")

    try await cache.clear()
    #expect(await cache.markdown(for: key) == nil)
}

@Test func cacheKeysIncludeToolAndParameters() {
    let base = ResultCache.makeKey(imageHash: "image", tool: "describe_image", parameters: ["detail": "standard"])
    #expect(base == ResultCache.makeKey(imageHash: "image", tool: "describe_image", parameters: ["detail": "standard"]))
    #expect(base != ResultCache.makeKey(imageHash: "image", tool: "describe_ui", parameters: ["detail": "standard"]))
    #expect(base != ResultCache.makeKey(imageHash: "image", tool: "describe_image", parameters: ["detail": "brief"]))
    #expect(base != ResultCache.makeKey(imageHash: "other", tool: "describe_image", parameters: ["detail": "standard"]))
    #expect(base.count == 64)
}

@Test func cacheKeyIsIndependentOfParameterOrder() {
    let ordered = ResultCache.makeKey(imageHash: "image", tool: "ask_about_image", parameters: ["a": "1", "b": "2"])
    let reversed = ResultCache.makeKey(imageHash: "image", tool: "ask_about_image", parameters: ["b": "2", "a": "1"])
    #expect(ordered == reversed)
}

@Test func corruptCacheFileReadsAsMissing() async throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = try ResultCache(directory: directory, maximumBytes: 20_000)
    let key = ResultCache.makeKey(imageHash: "corrupt", tool: "extract_text", parameters: [:])
    try Data("{ not valid json".utf8).write(to: directory.appendingPathComponent(key).appendingPathExtension("json"))

    #expect(await cache.markdown(for: key) == nil)
}

@Test func clearOnEmptyCacheSucceeds() async throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = try ResultCache(directory: directory.appendingPathComponent("never-written"), maximumBytes: 1_000)

    try await cache.clear()
    try await cache.clear()
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("never-written").path))
}

@Test func evictsOldestEntryWhenOverSizeLimit() async throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Each entry encodes to roughly 345 bytes, so two fit under 800 bytes and three do not.
    let cache = try ResultCache(directory: directory, maximumBytes: 800)
    let payload = String(repeating: "m", count: 300)
    let keyA = ResultCache.makeKey(imageHash: "a", tool: "extract_text", parameters: [:])
    let keyB = ResultCache.makeKey(imageHash: "b", tool: "extract_text", parameters: [:])
    let keyC = ResultCache.makeKey(imageHash: "c", tool: "extract_text", parameters: [:])
    let now = Date()

    await cache.store(payload, for: keyA)
    try setModificationDate(now.addingTimeInterval(-300), for: keyA, in: directory)
    await cache.store(payload, for: keyB)
    try setModificationDate(now.addingTimeInterval(-200), for: keyB, in: directory)
    await cache.store(payload, for: keyC)

    #expect(await cache.markdown(for: keyA) == nil)
    #expect(await cache.markdown(for: keyB) == payload)
    #expect(await cache.markdown(for: keyC) == payload)
}

@Test func readingEntryRefreshesItsRecencyForEviction() async throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = try ResultCache(directory: directory, maximumBytes: 800)
    let payload = String(repeating: "m", count: 300)
    let keyA = ResultCache.makeKey(imageHash: "a", tool: "extract_text", parameters: [:])
    let keyB = ResultCache.makeKey(imageHash: "b", tool: "extract_text", parameters: [:])
    let keyC = ResultCache.makeKey(imageHash: "c", tool: "extract_text", parameters: [:])
    let now = Date()

    await cache.store(payload, for: keyA)
    try setModificationDate(now.addingTimeInterval(-300), for: keyA, in: directory)
    await cache.store(payload, for: keyB)
    try setModificationDate(now.addingTimeInterval(-200), for: keyB, in: directory)

    #expect(await cache.markdown(for: keyA) == payload)
    await cache.store(payload, for: keyC)

    #expect(await cache.markdown(for: keyB) == nil)
    #expect(await cache.markdown(for: keyA) == payload)
    #expect(await cache.markdown(for: keyC) == payload)
}

private func setModificationDate(_ date: Date, for key: String, in directory: URL) throws {
    let url = directory.appendingPathComponent(key).appendingPathExtension("json")
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
}
