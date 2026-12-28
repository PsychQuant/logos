import SwiftUI
import LogosUsage

struct AccountList: View {
    let model: SwitcherModel
    let shortcut: (CswapTool, CswapIdentity?) -> Void
    let manage: (CswapIdentity?) -> Void
    @FocusState private var buttonFocus: CswapIdentity?

    var body: some View {
        let rows = model.visibleRows
        if model.refreshing && model.rows.isEmpty {
            ProgressView("讀取 cswap 帳號…").controlSize(.small)
        } else if model.problem == .notFound {
            CswapInstallation { Task { await model.refresh() } }
        } else if let problem = model.problem {
            AccountLoadFailure(problem: problem) { Task { await model.refresh() } }
        } else if model.rows.isEmpty {
            ContentUnavailableView {
                Label("尚無帳號", systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text("登入 Claude Code 帳號後，即可查看用量。")
            } actions: {
                Button("新增登入") { shortcut(.login, nil) }
                    .accessibilityIdentifier("switcher.newLogin")
            }
        } else if rows.isEmpty {
            ContentUnavailableView("找不到符合的帳號", systemImage: "magnifyingglass",
                                   description: Text("試試其他信箱、組織、別名或編號。"))
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            AccountComparisonRow(
                                row: row, suggested: model.suggestion == .result(.suggested(row.id.number)),
                                selected: model.focusedAccount == row.id,
                                enabled: model.canAct, buttonFocus: $buttonFocus,
                                shortcut: { shortcut($0, row.id) }
                            ) {
                                if row.display == .reloginRequired {
                                    manage(row.id)
                                } else {
                                    Task { await model.switchLogin(to: row.id) }
                                }
                            }
                        }
                    }
                }
                .onChange(of: model.focusedAccount) { _, target in
                    if let target { proxy.scrollTo(target, anchor: .center) }
                    buttonFocus = target
                }
                .onChange(of: buttonFocus) { _, target in
                    model.focusedAccount = target
                }
            }
        }
    }
}

/// The rest of Logos works without `cswap`, so this is no error.
private struct CswapInstallation: View {
    let retry: () -> Void
    private static let command = "uv tool install claude-swap"

    var body: some View {
        ContentUnavailableView {
            Label("需要 cswap 才能切換共用登入", systemImage: "arrow.triangle.2.circlepath")
        } description: {
            Text("cswap 是另外安裝的免費工具，會保存多個 Claude Code 登入並在它們之間切換。Logos 的其他功能不需要它。")
            HStack {
                Text(verbatim: Self.command)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("switcher.install")
                Button("複製", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.command, forType: .string)
                }
                .labelStyle(.iconOnly)
                .help("複製安裝指令")
                .accessibilityIdentifier("switcher.install.copy")
            }
            Text("在終端機執行上面的指令。沒有 uv 時可用 pipx install claude-swap。")
        } actions: {
            Button("裝好了，重新整理", action: retry)
                .accessibilityIdentifier("switcher.install.retry")
            if let page = URL(string: "https://github.com/realiti4/claude-swap") {
                Link("claude-swap 的說明", destination: page)
                    .accessibilityIdentifier("switcher.install.link")
            }
        }
    }
}

private struct AccountLoadFailure: View {
    let problem: SwitcherModel.Problem
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("無法讀取帳號", systemImage: "exclamationmark.triangle")
        } description: {
            switch problem {
            case .notFound: EmptyView()
            case .timedOut: Text("cswap 在 30 秒內沒有回應，請稍後再試。")
            case .unsupportedVersion: Text("不支援這版 cswap 的資料格式，請使用 JSON 格式第 1 版。")
            case .invalidResponse: Text("無法核對帳號清單，已暫停切換。")
            case .failed: Text("cswap 執行失敗，請確認程式與登入狀態。")
            }
        } actions: {
            Button("重新整理", action: retry)
        }
    }
}

private struct AccountComparisonRow: View {
    let row: UsageComparison
    let suggested: Bool
    let selected: Bool
    let enabled: Bool
    let buttonFocus: FocusState<CswapIdentity?>.Binding
    let shortcut: (CswapTool) -> Void
    let change: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                AccountLabel(account: row.account)
                Spacer(minLength: 4)
                if row.display == .reloginRequired {
                    Label(row.account.active ? "使用中，需重新登入" : "需重新登入",
                          systemImage: "exclamationmark.circle")
                        .font(.callout).foregroundStyle(.secondary).fixedSize()
                        .accessibilityIdentifier("quota.\(row.id.number).relogin")
                    Button("重新登入", action: change)
                        .disabled(!enabled)
                        .focused(buttonFocus, equals: row.id)
                        .accessibilityLabel("重新登入帳號 \(row.id.number)，\(row.account.accessibleIdentity)")
                        .accessibilityIdentifier("switcher.relogin.\(row.id.number)")
                        .help("選擇帳號 #\(row.id.number) 的登入方式，再開始登入。")
                } else if row.account.active {
                    Label {
                        Text("使用中").font(.callout.weight(.medium))
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                } else {
                    if suggested {
                        Label("建議", systemImage: "lightbulb.fill").foregroundStyle(.tint).font(.caption)
                    }
                    Button("切換共用登入", action: change)
                        .disabled(!enabled)
                        .focused(buttonFocus, equals: row.id)
                        .accessibilityLabel("切換共用登入至帳號 \(row.id.number)，\(row.account.accessibleIdentity)")
                        .accessibilityIdentifier("switcher.switch.\(row.id.number)")
                }
                Menu {
                    ForEach(row.account.shortcuts) { tool in
                        if tool == .run || tool == .move { Divider() }
                        Button(tool.title + "…") { shortcut(tool) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(!enabled)
                .accessibilityLabel("帳號 \(row.id.number) 的更多操作")
                .accessibilityIdentifier("switcher.actions.\(row.id.number)")
                .help("用量上限、別名、輪替與其他帳號操作")
            }
            if row.display != .reloginRequired {
                QuotaColumns(row: row)
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 18)
        .background(Color.accentColor.opacity(selected ? 0.12 : suggested ? 0.065 : 0))
        .overlay(alignment: .bottom) { Divider().padding(.horizontal, 18) }
    }
}

extension CswapAccount {
    var shortcuts: [CswapTool] {
        var tools: [CswapTool] = [.threshold, .priority, .alias]
        if let rotationDisabled { tools.append(rotationDisabled ? .enable : .disable) }
        tools += [.relogin, .run, .rc, .desktop, .map, .move, .swap, .export]
        return tools
    }
}

private extension CswapAccount {
    var accessibleIdentity: String {
        [id.email, organizationName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "，")
    }
}

private struct AccountLabel: View {
    let account: CswapAccount

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: "#\(account.id.number)")
                .font(.system(.callout, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .frame(minWidth: 34, minHeight: 29)
                .padding(.horizontal, 2)
                .foregroundStyle(account.active ? Color.accentColor : .secondary)
                .background(.quinary, in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 2) {
                let alias = account.alias.flatMap { $0.isEmpty ? nil : $0 }
                Text(verbatim: alias ?? account.id.email).font(.body.weight(.semibold))
                    .truncationMode(.middle)
                let details = [alias == nil ? nil : account.id.email, account.organizationName]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
                if !details.isEmpty {
                    Text(verbatim: details).font(.caption).foregroundStyle(.secondary).truncationMode(.middle)
                }
            }
            .lineLimit(1)
            .help([account.id.email, account.organizationName].compactMap { $0 }.joined(separator: " · "))
        }
    }
}

private struct QuotaColumns: View {
    let row: UsageComparison

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 22), count: row.columnCount),
                  alignment: .leading, spacing: 12) {
            if row.display == .standard {
                UsageMeter(label: "五小時", reading: row.fiveHour)
                    .accessibilityIdentifier("quota.\(row.id.number).fiveHour")
            }
            UsageMeter(label: "每週", reading: row.sevenDay)
                .accessibilityIdentifier("quota.\(row.id.number).sevenDay")
            ForEach(row.scoped) { limit in
                UsageMeter(label: limit.label, reading: limit.window)
                    .accessibilityIdentifier("quota.\(row.id.number).model.\(limit.id)")
            }
        }
    }
}

private struct UsageMeter: View {
    let label: String
    let reading: UsageWindow?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(verbatim: label).fontWeight(.medium).lineLimit(1)
                Spacer(minLength: 2)
                if let reading {
                    Text("\(reading.utilizationPercent)% 已用").monospacedDigit()
                } else {
                    Text("未知").foregroundStyle(.secondary)
                }
            }
            GeometryReader { geometry in
                Capsule().fill(.quaternary)
                    .overlay(alignment: .leading) {
                        if let reading {
                            Capsule().fill(UsageLevel(fraction: reading.utilizationFraction).color)
                                .frame(width: geometry.size.width * reading.utilizationFraction)
                        }
                    }
            }
            .frame(height: 5)
            if let reset = reading?.resetsAt {
                Text("\(reset, format: .dateTime.month(.defaultDigits).day().hour().minute()) 重置")
                    .foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text("重置時間未知").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }
}
