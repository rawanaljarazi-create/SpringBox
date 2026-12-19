import SwiftUI
import UIKit
import SwiftTerm

/// Real upstream SwiftTerm VT100/xterm TerminalView bridge wired to DarwinShell (/var/jb).
struct SwiftTermBridgeView: UIViewRepresentable {
    let springBoard: SpringBoardState
    let sileo: SileoStore
    let controller: SwiftTermController

    func makeUIView(context: Context) -> TerminalView {
        let tv = TerminalView(frame: .zero)
        tv.nativeBackgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1.0)
        tv.nativeForegroundColor = UIColor(red: 0.90, green: 0.94, blue: 0.96, alpha: 1.0)
        tv.caretColor = UIColor(Color(hex: "2CB1BC"))
        tv.font = UIFont.monospacedSystemFont(ofSize: 13.0, weight: .regular)
        tv.terminalDelegate = controller
        controller.attach(terminalView: tv, springBoard: springBoard, sileo: sileo)
        return tv
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {}
}

@MainActor
final class SwiftTermController: ObservableObject, TerminalViewDelegate {
    private weak var terminalView: TerminalView?
    private weak var springBoard: SpringBoardState?
    private weak var sileo: SileoStore?
    private let shell = DarwinShell()
    private var lineBuffer: String = ""
    private var historyCursor: Int = 0
    private var didBoot = false

    @Published var currentPath: String = "/var/jb"

    func attach(terminalView: TerminalView, springBoard: SpringBoardState, sileo: SileoStore) {
        self.terminalView = terminalView
        self.springBoard = springBoard
        self.sileo = sileo
        guard !didBoot else { return }
        didBoot = true
        feedLine("\u{1B}[1;36mSpringBox NewTerm\u{1B}[0m — powered by \u{1B}[1mSwiftTerm VT100\u{1B}[0m + \u{1B}[32mDarwinFS (/var/jb)\u{1B}[0m")
        feedLine("Type \u{1B}[1mhelp\u{1B}[0m, \u{1B}[1msbprobe\u{1B}[0m, \u{1B}[1mdpkg -l\u{1B}[0m, or \u{1B}[1mls -la\u{1B}[0m.")
        feedPrompt()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            _ = terminalView.becomeFirstResponder()
        }
    }

    func runQuickCommand(_ cmd: String) {
        guard let tv = terminalView else { return }
        // Clear any partial buffer visually
        for _ in lineBuffer { tv.feed(text: "\u{08} \u{08}") }
        lineBuffer = cmd
        tv.feed(text: cmd)
        submitCurrentLine()
    }

    func navigateHistory(up: Bool) {
        guard let tv = terminalView, !shell.history.isEmpty else { return }
        if up {
            historyCursor = max(0, historyCursor - 1)
        } else {
            historyCursor = min(shell.history.count, historyCursor + 1)
        }
        for _ in lineBuffer { tv.feed(text: "\u{08} \u{08}") }
        if historyCursor < shell.history.count {
            lineBuffer = shell.history[historyCursor]
            tv.feed(text: lineBuffer)
        } else {
            lineBuffer = ""
        }
    }

    func sendCtrlC() {
        lineBuffer = ""
        terminalView?.feed(text: "^C\r\n")
        feedPrompt()
    }

    private func feedLine(_ text: String) {
        terminalView?.feed(text: text.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n")
    }

    private func feedPrompt() {
        currentPath = shell.cwd
        terminalView?.feed(text: shell.promptANSI)
    }

    private func submitCurrentLine() {
        let cmd = lineBuffer
        lineBuffer = ""
        terminalView?.feed(text: "\r\n")
        if let sb = springBoard, let sil = sileo {
            let res = shell.execute(cmd, springBoard: sb, sileo: sil)
            historyCursor = shell.history.count
            if res.clearScreen {
                terminalView?.feed(text: "\u{1B}[2J\u{1B}[H")
            } else if !res.output.isEmpty {
                feedLine(res.output)
            }
        }
        feedPrompt()
    }

    // MARK: - SwiftTerm TerminalViewDelegate (1.2.2)
    nonisolated func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
    nonisolated func setTerminalTitle(source: TerminalView, title: String) {}
    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    nonisolated func scrolled(source: TerminalView, position: Double) {}
    nonisolated func bell(source: TerminalView) {}
    nonisolated func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
    nonisolated func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    nonisolated func clipboardCopy(source: TerminalView, content: Data) {
        if let str = String(data: content, encoding: .utf8) {
            Task { @MainActor in UIPasteboard.general.string = str }
        }
    }

    nonisolated func requestOpenLink(source: TerminalView, link: String, params: [String : String]) {
        if let url = URL(string: link) {
            Task { @MainActor in UIApplication.shared.open(url) }
        }
    }

    nonisolated func send(source: TerminalView, data: ArraySlice<UInt8>) {
        let bytes = Array(data)
        Task { @MainActor [weak self] in
            self?.handleInputBytes(bytes)
        }
    }

    private func handleInputBytes(_ bytes: [UInt8]) {
        guard let tv = terminalView else { return }

        // Handle VT100 arrow keys: ESC [ A (up), ESC [ B (down)
        if bytes == [0x1B, 0x5B, 0x41] {
            navigateHistory(up: true)
            return
        }
        if bytes == [0x1B, 0x5B, 0x42] {
            navigateHistory(up: false)
            return
        }

        for b in bytes {
            switch b {
            case 0x0D, 0x0A: // Enter
                submitCurrentLine()
            case 0x7F, 0x08: // Backspace
                if !lineBuffer.isEmpty {
                    lineBuffer.removeLast()
                    tv.feed(text: "\u{08} \u{08}")
                }
            case 0x03: // Ctrl-C
                sendCtrlC()
            case 0x0C: // Ctrl-L
                tv.feed(text: "\u{1B}[2J\u{1B}[H")
                feedPrompt()
                tv.feed(text: lineBuffer)
            default:
                if b >= 0x20 && b < 0x7F {
                    let ch = String(UnicodeScalar(b))
                    lineBuffer.append(ch)
                    tv.feed(text: ch)
                }
            }
        }
    }
}

struct TerminalAppView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore
    @StateObject private var controller = SwiftTermController()

    private let quickCommands = ["ls -la", "dpkg -l", "sbprobe", "ipa list", "sbreload"]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "terminal.fill")
                    .foregroundColor(Color(hex: "2CB1BC"))
                Text("NewTerm • \(controller.currentPath)")
                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Close") {
                    sb.activeApp = nil
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(hex: "2CB1BC"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(hex: "11131A"))

            // Real upstream SwiftTerm VT100/xterm view
            SwiftTermBridgeView(springBoard: sb, sileo: sileo, controller: controller)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Quick-command & history bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { controller.navigateHistory(up: true) } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(TerminalKeyStyle())

                    Button { controller.navigateHistory(up: false) } label: {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(TerminalKeyStyle())

                    Button("^C") { controller.sendCtrlC() }
                        .buttonStyle(TerminalKeyStyle())

                    ForEach(quickCommands, id: \.self) { cmd in
                        Button(cmd) { controller.runQuickCommand(cmd) }
                            .buttonStyle(TerminalKeyStyle())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(Color(hex: "11131A"))
        }
        .background(Color(hex: "0A0D12").ignoresSafeArea())
    }
}

private struct TerminalKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(configuration.isPressed ? 0.25 : 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
