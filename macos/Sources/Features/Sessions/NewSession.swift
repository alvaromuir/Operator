#if os(macOS)
import AppKit
import SwiftUI

/// The kinds of session the sidebar's "New" menu can open, like Warp's new-session menu.
enum NewSessionKind: CaseIterable, Identifiable {
    // Menu order: alphabetical by title, with the cloud agent in its own group.
    case claude
    case codex
    case copilot
    case gemini
    case hermes
    case terminal
    case cloudClaude

    var id: Self { self }

    /// The kinds the menu and the command palette offer: all of them, less Hermes when it's
    /// turned off in Settings.
    static func offered(hermes: Bool = OperatorSettings.isOn(.hermes)) -> [NewSessionKind] {
        allCases.filter { $0 != .hermes || hermes }
    }

    var title: String {
        switch self {
        case .terminal: return "Terminal"
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        case .copilot: return "Copilot"
        case .hermes: return "Hermes"
        case .cloudClaude: return "Cloud Agent · Claude Code"
        }
    }

    var agent: VerticalTabAgentKind? {
        switch self {
        case .terminal: return nil
        case .claude, .cloudClaude: return .claude
        case .codex: return .codex
        case .gemini: return .gemini
        case .copilot: return .copilot
        case .hermes: return .hermes
        }
    }

    /// The binary to check for before showing the item (nil = always show).
    var binary: String? {
        switch self {
        case .terminal, .cloudClaude: return nil
        case .claude: return "claude"
        case .codex: return "codex"
        case .gemini: return "gemini"
        case .copilot: return "copilot"
        case .hermes: return "hermes"
        }
    }

    /// Typed into a normal shell, so the shell's features stay and exiting the agent
    /// returns to the prompt.
    var command: String? {
        switch self {
        case .terminal, .hermes: return nil
        case .claude: return "claude --dangerously-skip-permissions"
        case .codex: return "codex -a never"
        case .gemini: return "gemini --yolo"
        case .copilot: return "copilot --yolo"
        // A Claude Code cloud session (runs on Anthropic's servers, same as claude.ai/code).
        case .cloudClaude: return "claude --cloud --dangerously-skip-permissions"
        }
    }

    /// A new tab beside `owner`, or a new tile when it's a board.
    func open(from owner: BaseTerminalController) {
        var config = Ghostty.SurfaceConfiguration()
        config.workingDirectory = owner.focusedSurface?.pwd
        if let command { config.initialInput = command + "\n" }
        guard let surface = TerminalWindows.newTerminal(owner.ghostty, from: owner, config: config) else { return }
        if self == .hermes, let controller = TerminalWindows.controller(for: surface) {
            HermesSessions.shared.adopt(surface, in: controller)
        }
    }
}

/// "+ New" in the sidebar header, split in two: the main part opens a terminal, the chevron
/// opens a menu of every session kind. (SwiftUI menus drop custom label drawing on macOS, so
/// the chevron pops up an NSMenu instead.)
struct NewSessionMenu: View {
    let owner: BaseTerminalController
    let compact: Bool
    @State private var hoveringMain = false
    @State private var hoveringMenu = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let hovering = hoveringMain || hoveringMenu
        HStack(spacing: 0) {
            Button { NewSessionKind.terminal.open(from: owner) } label: {
                HStack(spacing: 6) {
                    PixelIconView(icon: .plus, color: hoveringMain ? Operator.gold : Operator.text.opacity(0.85), pixel: 1.5)
                    Text(compact ? "New" : "New tab")
                        .font(Operator.font(11.5, weight: .semibold))
                        .foregroundColor(hoveringMain ? Operator.gold : Operator.text.opacity(0.85))
                        .fixedSize()
                }
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .frame(maxHeight: .infinity)
                .background(hoveringMain ? Operator.raised : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveringMain = $0 }
            .help("New terminal")
            .accessibilityLabel("New terminal")

            Rectangle()
                .fill(hovering ? Operator.gold.opacity(0.45) : Operator.line)
                .frame(width: 1)

            Button { NewSessionMenuBuilder.popUp(for: owner) } label: {
                PixelIconView(icon: .chevronDown, color: hoveringMenu ? Operator.gold : Operator.text.opacity(0.85), pixel: 1.1)
                    .frame(width: 22)
                    .frame(maxHeight: .infinity)
                    .background(hoveringMenu ? Operator.raised : Color.clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveringMenu = $0 }
            .help("New session: agents, Docker, editors, localhost")
            .accessibilityLabel("More kinds of new session")
        }
        .frame(height: 28)
        .background(Operator.panel)
        .clipShape(shape)
        .overlay(shape.strokeBorder(hovering ? Operator.gold.opacity(0.55) : Operator.line, lineWidth: 1))
        .shadow(color: hovering ? Operator.gold.opacity(0.2) : .clear, radius: 6)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .fixedSize()
    }
}

enum NewSessionMenuBuilder {
    static func popUp(for owner: BaseTerminalController) {
        let menu = NSMenu()
        for kind in NewSessionKind.offered() {
            if let bin = kind.binary, ToolPath.find(bin) == nil { continue }
            if kind == .cloudClaude { menu.addItem(.separator()) }
            menu.addItem(ClosureMenuItem(kind.title, image: icon(for: kind)) { kind.open(from: owner) })
            if kind == .terminal { menu.addItem(dockerItem(owner)) }
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Code Editor", image: NSImage(systemSymbolName: "chevron.left.forwardslash.chevron.right", accessibilityDescription: nil)) {
            EditorPanel.shared.show(from: owner, folder: owner.focusedSurface?.pwd)
        })
        if ToolPath.find("nvim") != nil {
            menu.addItem(ClosureMenuItem("Neovim", image: NSImage(systemSymbolName: "character.cursor.ibeam", accessibilityDescription: nil)) {
                var config = Ghostty.SurfaceConfiguration()
                config.workingDirectory = owner.focusedSurface?.pwd
                config.initialInput = "nvim .\n"
                TerminalWindows.newTerminal(owner.ghostty, from: owner, config: config)
            })
        }
        if let item = externalEditorsItem(owner) { menu.addItem(item) }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Split Right", image: NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: nil)) {
            owner.splitRight(menu)
        })
        menu.addItem(ClosureMenuItem("Split Down", image: NSImage(systemSymbolName: "rectangle.split.1x2", accessibilityDescription: nil)) {
            owner.splitDown(menu)
        })
        if OperatorSettings.isOn(.localhost) {
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Localhost Server…", image: NSImage(systemSymbolName: "globe", accessibilityDescription: nil)) {
                LocalhostManager.showNewServer(folder: owner.focusedSurface?.pwd, from: owner)
            })
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private static func dockerItem(_ owner: BaseTerminalController) -> NSMenuItem {
        let item = NSMenuItem(title: "Isolated Session (Docker)", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil)
        let submenu = NSMenu()
        for kind in DockerSessionKind.allCases {
            if kind == .claude { submenu.addItem(.separator()) }
            submenu.addItem(ClosureMenuItem("\(kind.title) — \(kind.detail)", image: nil) { DockerSessions.open(kind, from: owner) })
        }
        submenu.addItem(.separator())
        let share = ClosureMenuItem("Share this tab's folder", image: nil) {
            let defaults = UserDefaults.standard
            defaults.set(!(defaults.object(forKey: DockerSessions.shareFolderKey) as? Bool ?? true), forKey: DockerSessions.shareFolderKey)
        }
        share.state = (UserDefaults.standard.object(forKey: DockerSessions.shareFolderKey) as? Bool ?? true) ? .on : .off
        submenu.addItem(share)
        item.submenu = submenu
        return item
    }

    /// Editors and IDEs that can open a folder, by bundle id; only installed ones are listed.
    private static let externalEditors = [
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "dev.zed.Zed",
        "com.apple.dt.Xcode", "com.jetbrains.intellij", "com.jetbrains.intellij.ce", "com.jetbrains.pycharm",
        "com.jetbrains.pycharm.ce", "com.jetbrains.WebStorm", "com.jetbrains.goland", "com.jetbrains.rider",
        "com.jetbrains.rustrover", "com.jetbrains.datagrip", "com.jetbrains.fleet", "com.sublimetext.4",
        "com.panic.Nova", "com.barebones.bbedit", "com.macromates.TextMate", "com.apple.TextEdit",
    ]

    private static func externalEditorsItem(_ owner: BaseTerminalController) -> NSMenuItem? {
        guard let folder = owner.focusedSurface?.pwd else { return nil }
        let workspace = NSWorkspace.shared
        let apps = externalEditors.compactMap { workspace.urlForApplication(withBundleIdentifier: $0) }
        guard !apps.isEmpty else { return nil }
        let item = NSMenuItem(title: "Open Folder In", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: nil)
        let submenu = NSMenu()
        for app in apps {
            let icon = workspace.icon(forFile: app.path)
            icon.size = NSSize(width: 16, height: 16)
            submenu.addItem(ClosureMenuItem(FileManager.default.displayName(atPath: app.path), image: icon) {
                workspace.open([URL(fileURLWithPath: folder)], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            })
        }
        item.submenu = submenu
        return item
    }

    /// Menu item icons are images, so draw each logo into one.
    private static func icon(for kind: NewSessionKind) -> NSImage? {
        if let agent = kind.agent, let asset = agent.logoAsset, let image = NSImage(named: asset),
           let copy = image.copy() as? NSImage {
            copy.size = NSSize(width: 16, height: 16)
            copy.isTemplate = agent.logoIsTemplate
            return copy
        }
        return NSImage(systemSymbolName: kind == .cloudClaude ? "cloud" : "apple.terminal", accessibilityDescription: nil)
    }
}

/// A menu item that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, image: NSImage?, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        self.target = self
        self.image = image
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}
#endif
