import SwiftUI

struct UsageLimitsView: View {
    let workspace: ToolWorkspace
    let run: () -> Void
    @State private var loading = true
    private var model: SwitcherModel { workspace.switcher }
    private var target: UsageLimits.Target? { workspace.limitTarget }
    private var editing: Bool { target != nil && workspace.result == nil }

    var body: some View {
        VStack(spacing: 0) {
            if loading {
                ProgressView("讀取用量上限…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let settings = model.limits {
                overview(settings)
                    .disabled(workspace.busy || model.status.isBusy || model.refreshing)
            } else {
                ContentUnavailableView("無法讀取上限", systemImage: "exclamationmark.triangle",
                    description: Text("請確認 cswap 支援設定查詢，再按「重新整理」。"))
            }
            Divider()
            footer
        }
        .task { await reload(refreshAccounts: false) }
    }

    private func reload(refreshAccounts: Bool) async {
        loading = true
        await workspace.loadLimits(reloadAccounts: refreshAccounts)
        if !Task.isCancelled { loading = false }
    }

    private func overview(_ settings: UsageLimits) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 12) {
                        settingCard(.common, value: settings.common,
                                    detail: settings.commonIsSet ? "未另設上限的帳號使用此值" : "cswap 預設值")
                        settingCard(.weekly, value: settings.weekly,
                                    detail: settings.weekly == nil ? "未另外設定每週門檻" : "優先套用至所有帳號的週額度")
                    }
                    .id("defaults")
                    VStack(alignment: .leading, spacing: 5) {
                        Text("個別帳號").font(.headline)
                        Text("每週上限優先於個別上限，也適用於納入輪替的模型週額度。")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.rows.isEmpty {
                        Text(model.problem == nil ? "尚無帳號。" : "無法讀取帳號，請重新整理。")
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(model.rows) { row in
                                accountRow(row, settings: settings)
                                    .overlay(alignment: .top) {
                                        if row.id != model.rows.first?.id {
                                            Divider().padding(.horizontal, 14)
                                        }
                                    }
                                    .id("limit-\(row.id.number)")
                            }
                        }
                        .background(.background, in: .rect(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary) }
                    }
                }
                .padding(20)
            }
            .task(id: target) {
                // Scroll after the editor has taken its space at the bottom.
                await Task.yield()
                guard !Task.isCancelled else { return }
                if case .account(let id) = target {
                    proxy.scrollTo("limit-\(id.number)", anchor: .bottom)
                } else if target != nil {
                    proxy.scrollTo("defaults")
                }
            }
        }
    }

    private func settingCard(_ scope: UsageLimits.Target, value: Double?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(scope.title, systemImage: scope == .common ? "gauge.with.dots.needle.67percent" : "calendar")
                    .font(.headline)
                Spacer()
                editButton(scope)
            }
            Text(value.map { UsageLimits.valueText($0) + "%" } ?? "沿用各帳號")
                .font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                .accessibilityIdentifier("limits.current.\(scope.identifier)")
            Text(detail).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(editing && target == scope ? Color.accentColor : Color.secondary.opacity(0.2))
        }
    }

    private func accountRow(_ row: UsageComparison, settings: UsageLimits) -> some View {
        let scope = UsageLimits.Target.account(row.id)
        let effective = settings.effective(for: row)
        return HStack(spacing: 12) {
            Text("#\(row.id.number)").monospacedDigit().fontWeight(.medium).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(verbatim: row.account.alias ?? row.id.email).fontWeight(.medium)
                    if let org = row.account.organizationName, !org.isEmpty && !org.hasPrefix(row.id.email) {
                        Text(verbatim: org).font(.callout).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1).truncationMode(.middle)
                HStack(spacing: 6) {
                    switch row.account.threshold {
                    case .inherited: Text("沿用共用上限")
                    case .custom(let value): Text("個別上限 \(UsageLimits.valueText(value))%")
                    case .invalid: Text("個別上限未知")
                    }
                    if row.account.rotationDisabled == true { Text("已暫停輪替") }
                    if row.display == .reloginRequired { Text("需重新登入").foregroundStyle(.orange) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .help([row.id.email, row.account.organizationName].compactMap { $0 }.joined(separator: " · "))
            Spacer(minLength: 4)
            if row.display == .standard {
                threshold("五小時", value: effective.fiveHour)
                    .accessibilityIdentifier("limits.fiveHour.\(row.id.number)")
            }
            threshold("每週", value: effective.weekly)
                .accessibilityIdentifier("limits.weekly.\(row.id.number)")
            editButton(scope).disabled(row.account.threshold == .invalid)
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .background(editing && target == scope ? Color.accentColor.opacity(0.1) : .clear,
                    in: .rect(cornerRadius: 10))
    }

    private func threshold(_ label: String, value: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value.map { UsageLimits.valueText($0) + "%" } ?? "未知")
                .fontWeight(.medium).monospacedDigit()
        }
        .frame(minWidth: 58, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    private func editButton(_ scope: UsageLimits.Target) -> some View {
        Button("調整") { workspace.beginLimitEdit(scope) }
            .disabled(editing)
            .accessibilityLabel("調整\(scope.title)")
            .accessibilityIdentifier("limits.edit.\(scope.identifier)")
    }

    @ViewBuilder private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if workspace.busy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("正在確認操作與上限…")
                    Spacer()
                    if workspace.terminal?.isRunning == true {
                        Button("中斷") { workspace.interrupt() }
                    }
                }
            } else if let result = workspace.result {
                HStack {
                    Text(result == .completed ? "已儲存並核對用量上限。" : result.description)
                        .foregroundStyle(result.isWarning ? Color.orange : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("limits.result")
                    Spacer()
                    Button(result == .completed ? "完成" : "重新整理") {
                        workspace.edit()
                        if result != .completed { Task { await reload(refreshAccounts: true) } }
                    }
                    .accessibilityIdentifier("limits.done")
                }
            } else if let target, let settings = model.limits {
                LimitEditControls(workspace: workspace, target: target, settings: settings, run: run)
            } else {
                if let warning = workspace.validation { Text(warning).foregroundStyle(.orange) }
                HStack {
                    Button("重新整理", systemImage: "arrow.clockwise") {
                        Task { await reload(refreshAccounts: true) }
                    }
                    .accessibilityIdentifier("limits.reload")
                    Spacer()
                    Button("查看 cswap 清單", action: run)
                        .accessibilityIdentifier("limits.list")
                    Button("自動輪替…") { workspace.select(.auto) }
                        .help("開啟自動輪替表單，預設只試算一次。")
                        .accessibilityIdentifier("limits.rotation")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .disabled(loading || (!workspace.busy && (model.status.isBusy || model.refreshing)))
    }
}

private struct LimitEditControls: View {
    let workspace: ToolWorkspace
    let target: UsageLimits.Target
    let settings: UsageLimits
    let run: () -> Void

    private var resetOption: String? {
        switch target {
        case .common: return settings.commonIsSet ? "恢復預設" : nil
        case .weekly: return settings.weekly == nil ? nil : "沿用各帳號門檻"
        case .account(let identity):
            guard let account = workspace.accounts.first(where: { $0.id == identity }),
                  case .custom = account.threshold else { return nil }
            return "沿用共用上限"
        }
    }

    private var reset: Bool { workspace.values["reset"] == "1" }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if case .account(let id) = target {
                let account = workspace.accounts.first { $0.id == id }
                Text(verbatim: [id.email, account?.organizationName].compactMap { $0 }
                    .filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    .accessibilityIdentifier("limits.editingIdentity")
            }
            HStack(spacing: 8) {
                Text(target.title).fontWeight(.semibold)
                TextField("已用比例", text: Binding(
                    get: { workspace.values["value"] ?? "" },
                    set: { workspace.set("value", to: $0) }
                ))
                .textFieldStyle(.roundedBorder).frame(width: 74).disabled(reset)
                .accessibilityIdentifier("limits.value")
                Text("%")
                if let label = resetOption {
                    Toggle(label, isOn: Binding(get: { reset }, set: { workspace.set("reset", to: $0 ? "1" : "0") }))
                        .toggleStyle(.checkbox).accessibilityIdentifier("limits.reset")
                }
                Spacer(minLength: 2)
                Button("取消") { workspace.edit() }.accessibilityIdentifier("limits.cancel")
                Button("儲存", action: run)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("limits.save")
            }
            Group {
                if let warning = workspace.validation {
                    Text(warning).foregroundStyle(.orange)
                } else if case .account(let identity) = target, let weekly = settings.weekly {
                    if workspace.switcher.rows.first(where: { $0.id == identity })?.display == .weeklyOnly {
                        Label("此帳號只有週額度，目前套用每週上限 \(UsageLimits.valueText(weekly))%。調整個別上限不會改變目前的切換時機。",
                              systemImage: "info.circle")
                            .accessibilityIdentifier("limits.weeklyOverrideNotice")
                    } else {
                        Text("可設定 40–99.9%。帳號 #\(identity.number) 的週額度仍優先使用每週上限 \(UsageLimits.valueText(weekly))%。")
                    }
                } else if reset {
                    Text("移除這一項設定後，會重新讀取 cswap 實際使用的值。")
                } else {
                    Text(target == .weekly ? "可設定 50–99.9%。設定後，所有帳號的週額度優先套用此值。" : "可設定 40–99.9%。達到門檻時，cswap 會在自動輪替期間評估切換。")
                }
            }
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
