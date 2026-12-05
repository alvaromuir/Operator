#if os(macOS)
import AppKit

/// Where a ⌘-clicked file path in the terminal opens: Operator's editor panel, Neovim in a
/// split beside the pane, or the app macOS picks.
enum FileOpenTarget: String, CaseIterable, Identifiable {
    case editor
    case neovim
    case system

    static let key = "OpenClickedFilesIn"

    var id: Self { self }

    var title: String {
        switch self {
        case .editor: return "Code Editor"
        case .neovim: return "Neovim"
        case .system: return "Default App"
        }
    }

    static var current: Self {
        UserDefaults.standard.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .editor
    }
}

enum FileOpener {
    /// Opens a clicked link inside Operator when it's a local text file. Returns false to
    /// leave it to the normal opener (URLs, folders, images, a setting of Default App).
    static func open(_ link: String, from surface: Ghostty.SurfaceView) -> Bool {
        let target = FileOpenTarget.current
        guard target != .system, let (path, line) = textFile(link, pwd: surface.pwd),
              let controller = TerminalWindows.controller(for: surface) else { return false }
        switch target {
        case .editor:
            guard OperatorSettings.isOn(.editor), !(controller is BoardController),
                  !HermesSessions.shared.isHermes(controller) else { return false }
            let panel = EditorPanel.shared
            let folder = panel.isVisible(controller) ? nil
                : VerticalTabsGit.repoRoot(containing: path)?.path ?? (path as NSString).deletingLastPathComponent
            panel.show(from: controller, folder: folder)
            panel.session(for: controller).webView.openFile(path, line: line)
        case .neovim:
            guard ToolPath.find("nvim") != nil else { return false }
            var config = Ghostty.SurfaceConfiguration()
            config.workingDirectory = surface.pwd
            config.initialInput = "nvim \(line.map { "+\($0) " } ?? "")\(shellQuoted(path)); exit\n"
            controller.newSplit(at: surface, direction: .right, baseConfig: config)
        case .system:
            return false
        }
        return true
    }

    /// The file and line a link names, when it's an existing local text file. Accepts
    /// `path`, `path:line`, `path:line:col` and `file://` URLs; relative paths resolve
    /// against the pane's folder.
    static func textFile(_ link: String, pwd: String?) -> (String, Int?)? {
        var raw = link
        // "main.swift:42" parses as a URL with scheme "main.swift", so require "://".
        if link.contains("://"), let url = URL(string: link), let scheme = url.scheme {
            guard scheme == "file" else { return nil }
            raw = url.path
        }
        var line: Int?
        var parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        // Trailing numbers are :line or :line:col.
        if parts.count > 2, Int(parts[parts.count - 1]) != nil, Int(parts[parts.count - 2]) != nil { parts.removeLast() }
        if parts.count > 1, let number = Int(parts[parts.count - 1]) {
            line = number
            parts.removeLast()
        }
        var path = (parts.joined(separator: ":") as NSString).expandingTildeInPath
        if !path.hasPrefix("/") {
            guard let pwd else { return nil }
            path = (pwd as NSString).appendingPathComponent(path)
        }
        path = (path as NSString).standardizingPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue,
              isText(path) else { return nil }
        return (path, line)
    }

    /// No NUL byte in the first 8 KB: text, not an image, PDF or binary.
    private static func isText(_ path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 8192)) ?? Data()
        return !head.contains(0)
    }

    private static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
#endif
