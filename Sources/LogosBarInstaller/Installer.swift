import SwiftUI

extension InstallError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidInstaller:
            "無法確認安裝程式的簽章或版本。請使用正式簽署的「安裝 Logos Switch」。"
        case .invalidApp:
            "無法確認 Logos Switch 的身分或內容。請確認是否有同名檔案、連結或未正式簽署的版本。"
        case .duplicate:
            "個人和共用的「應用程式」資料夾都有 Logos Switch。請先決定要保留哪一份。"
        case .versionConflict:
            "已安裝較新的版本，或建置編號與版本不一致。已保留原版。"
        case .differentLocation:
            "其他位置也有 Logos Switch 正在執行。請先結束該程式再試一次。"
        case .busy:
            "Logos Switch 還在執行。若正在切換帳號，請等候完成後再試一次。"
        case .cannotWrite:
            "無法更新「應用程式」資料夾。請確認寫入權限和可用空間。"
        case .changed:
            "安裝過程中檔案已變動。請確認安裝位置與版本後再試一次。"
        case .launch:
            "無法確認新版已啟動，已取消安裝。原本安裝的版本會保留。"
        case .restoredNotRunning:
            "已回復原版，但無法重新啟動。請從原位置手動開啟 Logos Switch。"
        case .recovery(let folder):
            "無法安全地自動回復。請保留以下資料夾中的檔案，勿再次安裝。\n\(folder.path)"
        }
    }
}

@main
@MainActor
final class Installer: NSObject, NSApplicationDelegate {
    private let state = InstallState()
    private var window: NSWindow?

    static func main() {
        switch InstallerMode(arguments: Array(CommandLine.arguments.dropFirst())) {
        case .invalid:
            FileHandle.standardError.write(Data("用法：LogosBarInstaller [--verify-only]\n".utf8))
            exit(EX_USAGE)
        case .verifyOnly:
            do {
                let version = try AppVerifier.live.verifyPair(at: Bundle.main.bundleURL)
                print("已驗證 Logos Switch \(version.name)（\(version.build)）")
                exit(EXIT_SUCCESS)
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(EXIT_FAILURE)
            }
        case .install:
            let app = NSApplication.shared
            let delegate = Installer()
            app.setActivationPolicy(.accessory)
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let host = NSHostingController(rootView: InstallerView(version: version, state: state))
        let panel = NSWindow(contentViewController: host)
        panel.title = "安裝 Logos Switch"
        panel.styleMask = [.titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.setContentSize(host.view.fittingSize)
        panel.center()
        window = panel
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()

        let runtime = RunningApp.live
        let task = Installation(
            installer: Bundle.main.bundleURL,
            personal: FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications"),
            shared: URL(filePath: "/Applications", directoryHint: .isDirectory),
            verifier: .live, stop: runtime.stop, launch: runtime.launch
        )
        Task {
            do {
                state.outcome = .success(try await task.run())
            } catch {
                state.outcome = .failure(error as? InstallError ?? .cannotWrite)
            }
            panel.setContentSize(host.view.fittingSize)
            panel.center()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        state.outcome == nil ? .terminateCancel : .terminateNow
    }
}

@MainActor @Observable
final class InstallState {
    var outcome: Result<InstallPlan.Action, InstallError>?
}

struct InstallerView: View {
    let version: String
    let state: InstallState

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 68, height: 68)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text("Logos Switch \(version)").font(.title2.bold())
                switch state.outcome {
                case nil:
                    Text("正在驗證並安裝，完成後會自動開啟。")
                    ProgressView().progressViewStyle(.linear)
                case .success(let action):
                    Label(action == .reopen ? "已是相同版本" : action == .update ? "更新完成" : "安裝完成",
                          systemImage: "checkmark.circle.fill").fontWeight(.medium)
                    Text("點 Dock 裡的 Logos Switch 圖示即可開啟。也可以按 ⌃⌥⌘L 或點選單列的循環箭頭。")
                case .failure(let failure):
                    Label("無法完成安裝", systemImage: "exclamationmark.triangle").fontWeight(.medium)
                    Text(failure.localizedDescription).textSelection(.enabled)
                }
                if state.outcome != nil {
                    Button("關閉") { NSApp.terminate(nil) }
                        .keyboardShortcut(.defaultAction)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(width: 322, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
