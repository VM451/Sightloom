import CryptoKit
import Foundation

public actor ResultCache {
    private struct Entry: Codable {
        var markdown: String
        var createdAt: Date
    }

    private let directory: URL
    private let maximumBytes: Int

    public init(directory: URL, maximumBytes: Int) throws {
        self.directory = directory
        self.maximumBytes = maximumBytes
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public static func makeKey(imageHash: String, tool: String, parameters: [String: String]) -> String {
        let parameterText = parameters.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        let input = "\(imageHash)\n\(tool)\n\(parameterText)"
        return SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public func markdown(for key: String) -> String? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url),
              let entry = try? JSONDecoder().decode(Entry.self, from: data) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return entry.markdown
    }

    public func store(_ markdown: String, for key: String) {
        let entry = Entry(markdown: markdown, createdAt: Date())
        guard let data = try? JSONEncoder().encode(entry) else { return }
        let url = fileURL(for: key)
        let temporary = url.appendingPathExtension("tmp")
        do {
            try data.write(to: temporary, options: [.atomic])
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
        } catch {
            try? data.write(to: url, options: [.atomic])
            try? FileManager.default.removeItem(at: temporary)
        }
        evictIfNeeded()
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func fileURL(for key: String) -> URL {
        directory.appendingPathComponent(key).appendingPathExtension("json")
    }

    private func evictIfNeeded() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        var total = 0
        var entries: [(url: URL, size: Int, date: Date)] = []
        for url in urls where url.pathExtension == "json" {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = values?.fileSize ?? 0
            total += size
            entries.append((url, size, values?.contentModificationDate ?? .distantPast))
        }
        guard total > maximumBytes else { return }
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.size
            if total <= maximumBytes { break }
        }
    }
}
