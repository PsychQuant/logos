import SwiftUI
import LogosUsage

struct SwitcherView: View {
    let workspace: ToolWorkspace
    private var model: SwitcherModel { workspace.switcher }
    let context: PanelContext
    let shortcut: (CswapTool, CswapIdentity?) -> Void
    let manage: (CswapIdentity?) -> Void

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(model: model, hasShortcut: context.hasShortcut, limits: { shortcut(.threshold, nil) }) { manage(nil) }
            if context.standaloneRuns { StandaloneNotice() }
            SwitcherTools(model: model)
            if let phase = workspace.loginPhase {
                LoginNotice(workspace: workspace, phase: phase) { manage(nil) }
            } else {
                PanelNotice(status: model.status, suggestion: model.suggestion) { number in
                    model.query = "#\(number)"
                }
            }
            Divider()
            AccountList(model: model, shortcut: shortcut, manage: manage)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background.opacity(0.5))
            Divider()
            PanelFooter(model: model, context: context)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.quaternary) }
    }
}

private struct PanelFooter: View {
    let model: SwitcherModel
    let context: PanelContext

    var body: some View {
        let sessions = context.sessions()
        VStack(alignment: .leading, spacing: 5) {
            if sessions > 0 {
                Label("Logos 有 \(sessions) 個 session 使用這份登入。切換後約 30 秒內會自己改用新的登入，Claude Code 可能先問你一次。",
                      systemImage: "terminal")
                    .accessibilityIdentifier("switcher.sessions")
            }
            HStack(alignment: .firstTextBaseline) {
                Label("影響一般終端機與 Logos 的 system 帳號，Logos 的其他帳號不受影響。", systemImage: "info.circle")
                Spacer()
                Text("\(model.visibleRows.count) / \(model.rows.count)")
                    .monospacedDigit()
                    .accessibilityLabel("顯示 \(model.visibleRows.count) 個帳號，共 \(model.rows.count) 個")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
    }
}

private struct StandaloneNotice: View {
    var body: some View {
        Label("獨立版 Logos Switch 正在執行，選單列圖示與快速鍵由它使用。可在 Logos 的設定移除它。",
              systemImage: "app.badge")
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .accessibilityIdentifier("switcher.standalone")
    }
}

private struct PanelHeader: View {
    let model: SwitcherModel
    let hasShortcut: Bool
    let limits: () -> Void
    let manage: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("共用登入").font(.title3.weight(.semibold))
                Button(action: manage) {
                    Label("管理", systemImage: "slider.horizontal.3")
                        .fixedSize()
                }
                .accessibilityIdentifier("switcher.manage")
                .help("管理 cswap 帳號與設定")
                Button(action: limits) {
                    Label("用量上限", systemImage: "gauge.with.dots.needle.67percent")
                        .fixedSize()
                }
                .accessibilityIdentifier("switcher.limits")
                .help("調整共用、每週與個別帳號的自動切換門檻")
                .disabled(model.status.isBusy || model.refreshing)
                Spacer()
                if hasShortcut {
                    Text("⌃⌥⌘L").font(.callout).foregroundStyle(.secondary)
                } else {
                    Label("快速鍵無法使用", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                        .help("⌃⌥⌘L 由別的程式使用。請從選單列圖示或 Logos 的「視窗」選單開啟。")
                        .accessibilityIdentifier("switcher.shortcutUnavailable")
                }
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 22)
                }
                .accessibilityLabel("重新整理")
                .accessibilityIdentifier("switcher.refresh")
                .help("重新整理（⌘R）")
                .keyboardShortcut("r")
                .disabled(model.refreshing || model.status.isBusy)
            }
            .buttonStyle(.borderless)
            HStack(spacing: 7) {
                Text("目前使用").foregroundStyle(.secondary)
                if let active = model.active {
                    Text(verbatim: "#\(active.id.number)").monospacedDigit().fontWeight(.medium)
                    Text(verbatim: active.id.email).truncationMode(.middle)
                    if let organization = active.organizationName, !organization.isEmpty {
                        Text(verbatim: "·  \(organization)").foregroundStyle(.secondary)
                    }
                } else if model.refreshing {
                    Text("讀取中…")
                } else if model.problem != nil {
                    Text("無法確認")
                } else {
                    Text("目前沒有使用清單中的帳號")
                }
                if model.refreshing { ProgressView().controlSize(.small) }
            }
            .font(.callout)
            .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.top, 15)
    }
}

private struct SwitcherTools: View {
    @Bindable var model: SwitcherModel
    @FocusState private var searching: Bool

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("搜尋帳號、信箱或組織", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .accessibilityLabel("搜尋別名、信箱、組織或帳號編號")
                    .accessibilityIdentifier("switcher.search")
                    .onSubmit { searching = true }
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                        searching = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("清除搜尋")
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(searching ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.2))
            }
            Picker("排序", selection: $model.order) {
                ForEach(UsageSortOrder.allCases) { order in
                    Text(order.label).tag(order)
                }
            }
            .labelsHidden()
            .frame(width: 122)
            .help("重置緊迫度依每週剩餘額度除以距重置的小時數排序，越少越靠前。")
            Button {
                Task { await model.preview() }
            } label: {
                Label("試算建議", systemImage: "lightbulb")
            }
            .help("依照 cswap 的設定試算，不會切換帳號")
            .accessibilityIdentifier("switcher.preview")
            .disabled(!model.canAct || model.suggestion == .loading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .onAppear { searching = true }
    }
}

private struct LoginNotice: View {
    let workspace: ToolWorkspace
    let phase: ToolWorkspace.LoginPhase
    let resume: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            switch phase {
            case .checking: Text("正在核對登入帳號…")
            case .waiting:
                if let account = workspace.values["account"] {
                    Text("正在等候帳號 #\(account) 授權")
                } else {
                    Text("正在等候新帳號授權")
                }
            case .cancelling: Text("正在取消登入…")
            case .retryCancellation: Text("登入程序尚未結束")
            case .refreshing: Text("正在重新整理帳號…")
            }
            Spacer()
            Button("回到登入", action: resume)
                .accessibilityIdentifier("switcher.returnToLogin")
            if phase.canCancel {
                Button(phase.cancelTitle) { workspace.interrupt() }
                    .accessibilityIdentifier("switcher.cancelLogin")
            }
        }
        .font(.callout)
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }
}

private struct PanelNotice: View {
    let status: SwitcherModel.Status
    let suggestion: SwitcherModel.Suggestion
    let showSuggestion: (Int) -> Void

    var body: some View {
        Group {
            switch status {
            case .managing: Label("操作進行中，按「管理」回到操作視窗。", systemImage: "macwindow")
            case .checking: Label("正在核對帳號與組織…", systemImage: "person.text.rectangle")
            case .switching: Label("正在切換共用登入…", systemImage: "arrow.triangle.2.circlepath")
            case .pending: Label("切換仍在進行，請等候確認。", systemImage: "clock")
            case .confirmed:
                Label {
                    Text("已切換共用登入。已開啟的工具可能稍後才會更新。")
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            case .alreadyActive: Label("共用登入原本就是這個帳號。", systemImage: "checkmark.circle")
            case .staleSelection: Label("帳號清單已變動，請重新選擇。", systemImage: "exclamationmark.triangle")
            case .failed: Label("切換失敗，仍使用原帳號。", systemImage: "xmark.circle")
            case .unconfirmed: Label("切換結果尚未確認，請重新整理。", systemImage: "questionmark.circle")
            case .idle: EmptyView()
            }
            switch suggestion {
            case .idle: EmptyView()
            case .loading: Label("正在試算…", systemImage: "clock")
            case .result(.suggested(let number)):
                HStack {
                    Label("建議使用 #\(number)，尚未切換。", systemImage: "lightbulb.fill")
                    Spacer()
                    Button("查看建議帳號") { showSuggestion(number) }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("switcher.showSuggestion")
                }
            case .result(.noChange): Label("目前不必切換帳號。", systemImage: "checkmark.circle")
            case .result(.blocked): Label("目前沒有適合切換的帳號。", systemImage: "pause.circle")
            case .unavailable: Label("暫時無法試算，仍可自行選擇帳號。", systemImage: "exclamationmark.circle")
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }
}
