import Foundation
import CryptoKit

struct Book: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let isPDF: Bool
}

struct Anchor: Codable, Equatable {
    var page: Int
    var rects: [CGRect] = []
    var offset: Int = 0
    var length: Int = 0
}

struct Passage: Codable, Equatable {
    var text: String
    var anchors: [Anchor]
    var region = false
    var page: Int { anchors.first?.page ?? 0 }
}

struct Mark: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case highlight, underline, note, bookmark, vocabulary }
    var id = UUID()
    let kind: Kind
    let passage: Passage
    var content = ""
}

struct ReadingState: Codable {
    var location = Anchor(page: 0)
    var marks: [Mark] = []
}

struct Shelf {
    let base: URL
    init(base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HyReader", isDirectory: true)) { self.base = base }
    var shelfURL: URL { base.appendingPathComponent("books.json") }
    func content(_ book: Book) -> URL { base.appendingPathComponent(book.id + (book.isPDF ? ".pdf" : ".md")) }
    func stateURL(_ book: Book) -> URL { base.appendingPathComponent(book.id + ".json") }
    func read<T: Decodable>(_ url: URL, fallback: T) throws -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return fallback }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
    func save<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
    func importFile(_ url: URL) throws -> Book {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard ["pdf", "md", "markdown", "txt"].contains(ext) else { throw ReaderError.format }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let pdf = ext == "pdf"
        guard !data.isEmpty, pdf || String(data: data, encoding: .utf8) != nil else { throw ReaderError.format }
        let book = Book(id: (pdf ? "p" : "m") + digest, name: url.lastPathComponent, isPDF: pdf)
        let target = content(book)
        if !FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
        }
        return book
    }
}

enum ReaderError: LocalizedError {
    case format, locked
    var errorDescription: String? {
        switch self {
        case .format: return "无法读取文件。请选择有效的 PDF 或 UTF-8 编码的 Markdown / TXT。"
        case .locked: return "此 PDF 已加密，请先在“文件”中解锁并保存副本。"
        }
    }
}

struct Chapter: Identifiable {
    let id = UUID()
    let title: String
    let depth: Int
    let anchor: Anchor
}

enum ReadingText {
    static func clean(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\u{00AD}", with: "")
            .replacingOccurrences(of: #"(?<=[a-z])-\s*\n\s*(?=[a-z])"#, with: "", options: .regularExpression)
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func english(_ raw: String) -> String {
        let result = clean(raw.replacingOccurrences(of: #"[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}\p{Bopomofo}。、，；！？]+"#, with: " ", options: .regularExpression))
        return result.range(of: "[A-Za-z]", options: .regularExpression) == nil ? "" : result
    }
}
