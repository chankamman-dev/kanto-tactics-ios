import Foundation
import UniformTypeIdentifiers
import WebKit

enum LocalWeb {
    static let home = URL(string: "ktlocal://game/index.html")!
    static let library = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Sites")
    static var active: URL? {
        guard let id = UserDefaults.standard.string(forKey: "kt_folder"), UUID(uuidString: id) != nil else { return nil }
        let root = library.appendingPathComponent(id)
        return FileManager.default.fileExists(atPath: root.appendingPathComponent("index.html").path) ? root : nil
    }
    enum Failure: LocalizedError {
        case missing, unsupported
        var errorDescription: String? {
            switch self {
            case .missing: return "请选择包含 index.html 和配套资源的文件夹。"
            case .unsupported: return "目录包含链接、特殊文件或过大的内容，无法导入。"
            }
        }
    }

    static func install(from src: URL) throws -> String {
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        guard (try? src.appendingPathComponent("index.html").resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { throw Failure.missing }
        let id = UUID().uuidString
        let dest = library.appendingPathComponent(id)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        var count = 0, total = 0
        func copy(_ dir: URL, _ output: URL, _ depth: Int) throws {
            guard depth < 48 else { throw Failure.unsupported }
            for file in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                let attrs = try file.resourceValues(forKeys: [.isRegularFileKey,.isDirectoryKey,.isSymbolicLinkKey,.fileSizeKey])
                count += 1
                total += attrs.fileSize ?? 0
                guard attrs.isSymbolicLink != true, count <= 50000, total <= 2_147_483_648 else { throw Failure.unsupported }
                let out = output.appendingPathComponent(file.lastPathComponent)
                if attrs.isDirectory == true {
                    try fm.createDirectory(at: out, withIntermediateDirectories: false)
                    try copy(file, out, depth+1)
                } else if attrs.isRegularFile == true {
                    try fm.copyItem(at: file, to: out)
                } else { throw Failure.unsupported }
            }
        }
        do {
            try copy(src, dest, 0)
            let entry = dest.appendingPathComponent("index.html")
            guard (try entry.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else { throw Failure.missing }
            return id
        } catch {
            try? fm.removeItem(at: dest)
            throw error
        }
    }
}

// No HTTP listener. Serve only the selected folder to documents on the local origin.
final class LocalScheme: NSObject, WKURLSchemeHandler {
    var enabled = false
    private var pending = Set<ObjectIdentifier>()
    private let queue = DispatchQueue(label: "kt.local.assets", qos: .userInitiated)
    private static let types = [
        "js":"text/javascript", "mjs":"text/javascript", "css":"text/css", "html":"text/html",
        "json":"application/json", "wasm":"application/wasm", "woff2":"font/woff2",
        "woff":"font/woff", "svg":"image/svg+xml", "webp":"image/webp", "ogg":"audio/ogg"
    ]

    static func path(_ url: URL, in root: URL) -> URL? {
        guard url.scheme == "ktlocal", url.host == "game" else { return nil }
        var path = url.path(percentEncoded: false)
        if path.hasSuffix("/") || path.isEmpty { path += "index.html" }
        let parts = path.split(separator: "/")
        guard !path.contains("\0"), !parts.contains(where: { $0.hasPrefix(".") }) else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let file = parts.reduce(base) { $0.appendingPathComponent(String($1)) }.resolvingSymlinksInPath().standardizedFileURL
        return file.path.hasPrefix(base.path + "/") ? file : nil
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard enabled, let root = LocalWeb.active, let url = task.request.url,
              let file = Self.path(url, in: root) else {
            task.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }
        let id = ObjectIdentifier(task)
        pending.insert(id)
        queue.async {
            let ext = file.pathExtension.lowercased()
            let type = Self.types[ext] ?? UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
            let result = Result { try Data(contentsOf: file, options: .mappedIfSafe) }
            DispatchQueue.main.async {
                guard self.pending.remove(id) != nil else { return }
                guard case .success(let data) = result else {
                    task.didFailWithError(URLError(.fileDoesNotExist))
                    return
                }
                let headers = [
                    "Content-Type": type, "Content-Length": String(data.count), "Cache-Control": "no-store",
                    "Access-Control-Allow-Origin": "ktlocal://game",
                    "Content-Security-Policy": "default-src 'self' data: blob:; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval' blob:; style-src 'self' 'unsafe-inline'; connect-src 'self' data: blob:; object-src 'none'; form-action 'none'; base-uri 'self'"
                ]
                guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
                    task.didFailWithError(URLError(.badServerResponse))
                    return
                }
                task.didReceive(response)
                task.didReceive(data)
                task.didFinish()
            }
        }
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        pending.remove(ObjectIdentifier(task))
    }
}
