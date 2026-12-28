import LogosBar
import SwiftUI

/// The settings of the panel that changes the login all `claude`s share (#166).
struct SharedLoginSection: View {
    let login: SharedLogin
    @Environment(GeneralSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings

        Section("共用登入") {
            Toggle("在選單列顯示圖示", isOn: $settings.showsSharedLoginIcon)
                .accessibilityIdentifier("logos.settings.sharedLoginIcon")
                .onChange(of: settings.showsSharedLoginIcon) { _, shows in login.showsIcon = shows }
            HStack {
                Text("一般終端機與 Logos 的 system 帳號共用的登入，由 cswap 切換。也可以按 ⌃⌥⌘L 打開面板。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("開啟面板", action: login.openPanel)
                    .accessibilityIdentifier("logos.settings.openSharedLogin")
            }
            StandaloneSwitcherRow(standalone: login.standalone)
        }
        .onAppear { login.standalone.refresh() }
    }
}

/// Offers to remove the app this panel came from, while it is there.
private struct StandaloneSwitcherRow: View {
    let standalone: StandaloneSwitcher
    @State private var isAsking = false
    /// The copies that the question names.
    @State private var asked: [StandaloneCopy] = []
    @State private var isRemoving = false
    @State private var problem: String?

    var body: some View {
        if !standalone.copies.isEmpty || problem != nil {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(standalone.isRunning
                        ? "獨立版 Logos Switch 正在執行，圖示與快速鍵由它使用。"
                        : "獨立版 Logos Switch 已經不需要了。")
                    Spacer()
                    Button("移到垃圾桶…") {
                        asked = standalone.copies
                        isAsking = true
                    }
                        .disabled(isRemoving || standalone.copies.isEmpty)
                        .accessibilityIdentifier("logos.settings.removeStandaloneSwitcher")
                }
                ForEach(standalone.copies, id: \.self) { copy in
                    Text(copy.url.path(percentEncoded: false))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                }
            }
            .confirmationDialog("要把獨立版 Logos Switch 移到垃圾桶嗎？", isPresented: $isAsking) {
                Button("移到垃圾桶", role: .destructive, action: remove)
                Button("取消", role: .cancel) {}
            } message: {
                Text(asked.map { $0.url.path(percentEncoded: false) }.joined(separator: "\n")
                    + "\n\n它會先結束。cswap 的帳號與設定不受影響。")
            }
        }
    }

    private func remove() {
        isRemoving = true
        problem = nil
        Task {
            switch await standalone.moveToTrash(asked) {
            case .moved: break
            case .busy: problem = "它還有操作在進行，沒有結束。請先在它的視窗完成或取消，再試一次。"
            case .failed: problem = "無法移到垃圾桶。請在 Finder 手動移除。"
            }
            isRemoving = false
        }
    }
}
