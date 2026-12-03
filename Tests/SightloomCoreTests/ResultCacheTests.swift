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
