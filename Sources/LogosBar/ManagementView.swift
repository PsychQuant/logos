import SwiftUI

struct ManagementView: View {
    let workspace: ToolWorkspace
    let run: () -> Void
    let choose: (ToolField) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ToolSidebar(workspace: workspace)
                .frame(width: 220)
                .disabled(workspace.busy)
            Divider()
            VStack(spacing: 0) {
                OperationHeading(tool: workspace.tool, values: workspace.values)
                Divider()
                if workspace.tool == .threshold && (workspace.limitTarget != nil ||
                    (workspace.terminal == nil && workspace.result == nil)) {
                    UsageLimitsView(workspace: workspace, run: run)
                        .id(workspace.limitPage)
                } else {
                    if let terminal = workspace.terminal {
                        InteractiveSurface(terminal: terminal)
                            .id(ObjectIdentifier(terminal))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(10)
                            .background(Color(nsColor: .textBackgroundColor))
                    } else {
                        OperationFields(workspace: workspace, choose: choose)
                            .disabled(workspace.busy || workspace.result != nil)
                    }
                    Divider()
                    OperationFooter(workspace: workspace, run: run)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 850, minHeight: 525)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: workspace.switcher.rows.isEmpty, initial: true) { workspace.showFirstAccounts() }
    }
}

private struct ToolSidebar: View {
    @Bindable var workspace: ToolWorkspace

    var body: some View {
        let choices = workspace.matches
        let groups = Dictionary(grouping: choices, by: \.group)
        VStack(spacing: 8) {
            TextField("搜尋操作或指令", text: $workspace.query)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("tools.search")
                .padding(.horizontal, 12).padding(.top, 14)
            if choices.isEmpty {
                ContentUnavailableView("找不到操作", systemImage: "magnifyingglass")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(CswapTool.groups, id: \.self) { group in
                                if let entries = groups[group] {
                                    Text(group).font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 12)
                                    ForEach(entries) { tool in
                                        ToolButton(tool: tool, selected: workspace.tool == tool) {
                                            if workspace.tool != tool { workspace.select(tool) }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 10).padding(.bottom, 12)
                    }
                    .onChange(of: workspace.tool) { _, tool in proxy.scrollTo(tool.id) }
                }
            }
        }
        .background(.bar)
    }
}

private struct ToolButton: View {
    let tool: CswapTool
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: tool.icon)
                    .frame(width: 19)
                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                    .accessibilityHidden(true)
                Text(tool.title)
                    .lineLimit(1).fontWeight(selected ? .semibold : .regular)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 31)
            .background(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(hovering ? 0.1 : 0),
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("cswap \(tool.verb)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("tools.item.\(tool.id)")
    }
}

private extension CswapTool {
    static let groups = allCases.reduce(into: [String]()) { groups, tool in
        if !groups.contains(tool.group) { groups.append(tool.group) }
    }

    var icon: String {
        switch self {
        case .login: "person.crop.circle.badge.plus"
        case .relogin: "arrow.clockwise.circle"
        case .add: "person.badge.plus"
        case .addToken: "key"
        case .remove, .purge: "trash"
        case .disable: "pause.circle"
        case .enable: "play.circle"
        case .alias: "tag"
        case .swap: "arrow.left.arrow.right"
        case .move: "number"
        case .list, .tokens: "chart.bar"
        case .status: "person.crop.circle"
        case .threshold: "gauge.with.dots.needle.67percent"
        case .priority: "list.number"
        case .switchAccount: "arrow.triangle.2.circlepath"
        case .auto: "repeat"
        case .run, .tui: "terminal"
        case .rc: "antenna.radiowaves.left.and.right"
        case .desktop: "macwindow"
        case .map: "folder.badge.plus"
        case .unmap: "folder.badge.minus"
        case .export: "square.and.arrow.up"
        case .importAccounts, .importUsage: "square.and.arrow.down"
        case .unclaimed: "tray"
        case .watch: "waveform.path.ecg"
        case .config: "slider.horizontal.3"
        case .menubar: "menubar.rectangle"
        case .upgrade: "arrow.up.circle"
        case .help: "questionmark.circle"
        case .version: "info.circle"
        }
    }
}

private struct OperationHeading: View {
    let tool: CswapTool
    let values: [String: String]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                Image(systemName: tool.icon)
                    .font(.title2.weight(.medium)).foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(tool.title).font(.title.weight(.semibold))
                if tool == .relogin, let number = values["account"], !number.isEmpty {
                    Text(verbatim: "#\(number)").font(.title2.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                Text(verbatim: "cswap \(tool.verb)")
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text(tool.summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
    }
}

private struct OperationFields: View {
    let workspace: ToolWorkspace
    let choose: (ToolField) -> Void

    var body: some View {
        let fields = workspace.fields
        if fields.isEmpty {
            ContentUnavailableView {
                Label(workspace.tool.title, systemImage: workspace.tool.icon)
            } description: {
                Text(workspace.tool == .purge
                     ? "執行前須先確認，清除後無法使用原有的備份。"
                     : "按下「執行」後，結果會顯示在這個視窗。")
            }
        } else {
            Form {
                Section {
                    ForEach(fields) { field in
                        ToolFieldView(field: field, workspace: workspace, choose: choose)
                    }
                }
                if fields.contains(where: { $0.kind == .account }) && workspace.accounts.isEmpty {
                    Text("目前沒有可選的帳號，請先新增登入或加入目前帳號。")
                        .foregroundStyle(.secondary)
                }
                if workspace.tool.isLogin {
                    Section {
                        let browser = workspace.values["browser"] == "1"
                        Label(browser
                              ? "請先確認預設瀏覽器登入的是你要使用的帳號。開錯視窗時，請取消登入再重試。"
                              : "按「開始登入」後，複製連結到正確的瀏覽器或私密視窗。完成授權後，將授權碼貼回這裡並按 Return。",
                              systemImage: browser ? "safari" : "link")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.grouped)
            .id(workspace.tool)
        }
    }
}

private struct ToolFieldView: View {
    let field: ToolField
    let workspace: ToolWorkspace
    let choose: (ToolField) -> Void

    private var value: Binding<String> {
        Binding(get: { workspace.values[field.id] ?? field.defaultValue },
                set: { workspace.set(field.id, to: $0) })
    }

    var body: some View {
        Group {
            switch field.kind {
            case .account:
                Picker(field.title, selection: value) {
                    Text("選擇帳號").tag("")
                    ForEach(workspace.accounts) { account in
                        Text(verbatim: account.pickerLabel).tag(String(account.id.number))
                    }
                }
            case .text(let placeholder):
                TextField(field.title, text: value, prompt: Text(placeholder))
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
            case .choice(let options):
                let picker = Picker(field.title, selection: value) {
                    ForEach(options) { option in Text(option.title).tag(option.id) }
                }
                if field.id == "browser" {
                    picker.pickerStyle(.segmented).frame(maxWidth: 330)
                } else {
                    picker
                }
            case .toggle:
                Toggle(field.title, isOn: Binding(
                    get: { value.wrappedValue == "1" },
                    set: { value.wrappedValue = $0 ? "1" : "0" }
                ))
            case .directory, .openFile, .saveFile:
                LabeledContent(field.title) {
                    if !value.wrappedValue.isEmpty {
                        Text(verbatim: value.wrappedValue)
                            .lineLimit(1).truncationMode(.middle)
                            .help(value.wrappedValue)
                        Button { value.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("清除路徑")
                    }
                    Button("選擇…") { choose(field) }
                }
            case .arguments:
                VStack(alignment: .leading, spacing: 7) {
                    Text(field.title)
                    TextEditor(text: value)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 74)
                        .autocorrectionDisabled()
                        .accessibilityLabel(field.title)
                }
            }
        }
        .accessibilityIdentifier("field.\(field.id)")
    }
}

private extension CswapAccount {
    var pickerLabel: String {
        ["#\(id.number)", alias, id.email, organizationName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
}

private struct InteractiveSurface: NSViewRepresentable {
    let terminal: CswapTerminal

    func makeNSView(context: Context) -> CswapTerminal {
        DispatchQueue.main.async { terminal.focusInput() }
        return terminal
    }

    func updateNSView(_ view: CswapTerminal, context: Context) {}
}

private struct ManualLoginPrompt: View {
    let terminal: CswapTerminal
    @State private var copied: Bool?

    var body: some View {
        Group {
            switch copied {
            case true: Text("已複製。完成授權後，貼回授權碼並按 Return。")
            case false: Text("找不到完整連結，請稍後再試或選取連結按 ⌘C。")
            default: Text("請在正確的瀏覽器視窗開啟連結。")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        Button("複製登入連結") {
            copied = terminal.copyLoginLink { link in
                let clipboard = NSPasteboard.general
                clipboard.prepareForNewContents(with: .currentHostOnly)
                return clipboard.setString(link, forType: .string)
            }
            terminal.focusInput()
        }
        .accessibilityIdentifier("tools.copyLoginLink")
    }
}

private struct OperationFooter: View {
    let workspace: ToolWorkspace
    let run: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            if workspace.busy {
                ProgressView().controlSize(.small)
                if let phase = workspace.loginPhase {
                    switch phase {
                    case .checking:
                        Text("正在核對登入帳號…")
                        Spacer()
                    case .waiting:
                        if workspace.values["browser"] != "1", let terminal = workspace.terminal {
                            ManualLoginPrompt(terminal: terminal)
                        } else {
                            Text("等候瀏覽器授權。開錯視窗時，請取消登入後改用手動連結。")
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    case .cancelling:
                        Text("正在取消登入，請關閉先前的授權分頁。")
                        Spacer()
                    case .retryCancellation:
                        Text("登入程序尚未結束，可以再送一次取消要求。")
                        Spacer()
                    case .refreshing:
                        Text("正在重新整理帳號…")
                        Spacer()
                    }
                    if phase.canCancel {
                        Button(phase.cancelTitle) { workspace.interrupt() }
                            .accessibilityIdentifier("tools.cancelLogin")
                    }
                } else if workspace.terminal?.isRunning == true {
                    Text(workspace.interruptRequested ? "已送出中斷要求，等候程序結束。" : "執行中  ·  可直接輸入，或按 ⌘V 貼上。")
                    Spacer()
                    Button("中斷（Ctrl-C）") { workspace.interrupt() }
                        .accessibilityIdentifier("tools.interrupt")
                } else {
                    Text("正在確認操作與帳號狀態…")
                    Spacer()
                }
            } else if workspace.tool.isLogin && workspace.result == .cancelled {
                Label("已取消登入。請關閉先前的授權分頁，重試時使用新連結。", systemImage: "xmark.circle")
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tools.result")
                Spacer(minLength: 4)
                Button("重新選擇登入方式") { workspace.edit() }
                    .accessibilityIdentifier("tools.retryLogin")
            } else if let result = workspace.result {
                Text(result.description)
                    .foregroundStyle(result.isWarning ? Color.orange : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tools.result")
                Spacer(minLength: 4)
                if workspace.tool.isLogin, workspace.values["browser"] == "1", result.isWarning {
                    Button("改用手動連結") {
                        workspace.edit()
                        workspace.set("browser", to: "0")
                    }
                }
                Button("返回設定") { workspace.edit() }
                    .accessibilityIdentifier("tools.edit")
            } else {
                if let message = workspace.validation {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).accessibilityIdentifier("tools.validation")
                } else {
                    Text("操作由本機 cswap 執行。").foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button(action: run) {
                    Text(workspace.tool.isLogin ? "開始登入" : "執行")
                        .frame(minWidth: 70)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(workspace.switcher.status.isBusy || workspace.switcher.refreshing)
                .accessibilityIdentifier("tools.run")
            }
        }
        .frame(minHeight: 34).padding(.horizontal, 22).padding(.vertical, 13)
    }
}

extension ManagementResult {
    var isWarning: Bool {
        switch self {
        case .completed, .loginVerified, .noChange, .cancelled: false
        default: true
        }
    }

    var description: String {
        switch self {
        case .completed: "操作已結束，已重新整理帳號。"
        case .loginVerified: "已重新登入，並確認帳號可讀取用量。"
        case .unconfirmed: "無法確認帳號狀態，請重新整理清單後再確認。"
        case .exit(let code):
            if let code { "cswap 未完成操作（結束碼 \(code)）。" } else { "操作中斷，已停止執行。" }
        case .cancelled: "已送出中斷，請確認目前的帳號狀態。"
        case .busy: "目前正在處理其他操作，請稍後再試。"
        case .identityChanged: "帳號或編號已變動，請返回設定重新選擇。"
        case .limitsChanged: "用量上限已變動或無法核對，請重新讀取後再設定。"
        case .invalidDestination: "目的編號超出可用範圍，請確認目前的最高編號。"
        case .notFound: "找不到 cswap，請確認已安裝 claude-swap。"
        case .couldNotStart: "無法啟動 cswap，請確認安裝位置與工作資料夾。"
        case .noChange: "目前不需要切換帳號。"
        case .blocked: "沒有符合條件的可用帳號。"
        }
    }
}
