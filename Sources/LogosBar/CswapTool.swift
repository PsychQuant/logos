import Foundation

/// Only a validated form can create a request for the interactive terminal.
struct ToolRequest: Equatable, Sendable {
    let tool: CswapTool
    let arguments: [String]
    let directory: URL?
    let requiredSlots: [Int]
    let destinationSlots: [Int]
    let confirmation: String?
    let limitChange: UsageLimits.Change?

    fileprivate init(tool: CswapTool, arguments: [String], directory: URL?,
                     requiredSlots: [Int], destinationSlots: [Int], confirmation: String?,
                     limitChange: UsageLimits.Change?) {
        self.tool = tool
        self.arguments = arguments
        self.directory = directory
        self.requiredSlots = requiredSlots
        self.destinationSlots = destinationSlots
        self.confirmation = confirmation
        self.limitChange = limitChange
    }
}

struct ToolInputError: LocalizedError {
    let errorDescription: String?
    fileprivate init(_ message: String) { errorDescription = message }
}

enum CswapTool: String, Identifiable, CaseIterable, Sendable {
    case login, relogin, add, addToken = "add-token", remove, disable, enable, alias, swap, move
    case list, status, threshold, priority, tokens, switchAccount = "switch", auto
    case run, rc, desktop, map, unmap, export, importAccounts = "import", importUsage = "import-usage", unclaimed
    case tui, watch, config, menubar, upgrade, purge, help, version = "--version"

    var id: String { rawValue }
    var verb: String { self == .relogin ? "login" : rawValue }
    var isLogin: Bool { self == .login || self == .relogin }

    var group: String {
        switch self {
        case .login, .relogin, .add, .addToken, .remove, .disable, .enable, .alias, .swap, .move: "帳號"
        case .list, .status, .threshold, .priority, .tokens: "額度"
        case .switchAccount, .auto: "輪替"
        case .run, .rc, .desktop, .map, .unmap: "工作階段"
        case .export, .importAccounts, .importUsage, .unclaimed: "資料"
        case .tui, .watch, .config, .menubar, .upgrade, .purge, .help, .version: "工具"
        }
    }

    var title: String { labels.0 }
    var summary: String { labels.1 }

    private var labels: (String, String) {
        switch self {
        case .login: ("新增登入", "登入另一個帳號，保留目前的共用登入。")
        case .relogin: ("重新登入", "請確認帳號與組織，再選擇登入方式。")
        case .add: ("加入目前帳號", "將 Claude Code 目前的登入保存到 cswap。")
        case .addToken: ("加入權杖或金鑰", "執行後在下方的隱藏提示輸入設定權杖或 API 金鑰。")
        case .remove: ("移除帳號", "從 cswap 移除指定帳號與備份。")
        case .disable: ("暫停輪替", "保留帳號，但不再自動切換到這個帳號。")
        case .enable: ("恢復輪替", "讓指定帳號重新加入自動輪替。")
        case .alias: ("帳號別名", "列出、指定或移除簡短的帳號名稱。")
        case .swap: ("交換編號", "交換兩個帳號的編號，別名與備份會跟著帳號移動。")
        case .move: ("變更編號", "將帳號移至指定編號。若已有人使用，兩個帳號會交換編號。")
        case .list: ("帳號用量", "列出帳號、剩餘額度與重置時間。")
        case .status: ("目前登入", "查看共用帳號與額度。")
        case .threshold: ("用量上限", "設定用量達到多少時評估切換帳號。儲存門檻不會啟用自動輪替，也不會改變 Claude 方案額度。")
        case .priority: ("輪替優先順序", "設定帳號優先順序，須搭配對應的輪替策略。")
        case .tokens: ("用量明細", "依本機紀錄統計每次提問送出與收到的 token 數量。")
        case .switchAccount: ("切換共用登入", "指定帳號或依剩餘額度切換。共用登入的工具會受影響。")
        case .auto: ("自動輪替", "預設只試算一次。持續執行時可隨時中斷。")
        case .run: ("執行 Claude Code", "指定本次使用的帳號，或依工作資料夾選擇帳號。")
        case .rc: ("遠端控制", "以指定帳號啟動 Claude Code 遠端控制。")
        case .desktop: ("Claude Desktop", "列出或開啟各帳號的獨立視窗，也可刪除視窗資料。")
        case .map: ("資料夾對應", "查看對應或指定資料夾使用的帳號。")
        case .unmap: ("移除資料夾對應", "取消指定資料夾的帳號設定。")
        case .export: ("匯出帳號", "備份單一或全部帳號。請在下方的提示輸入密碼。")
        case .importAccounts: ("匯入帳號", "從備份檔加入帳號。預設保留已有的帳號。")
        case .importUsage: ("匯入用量", "採用另一台電腦匯出的帳號用量 JSON 檔。")
        case .unclaimed: ("未歸屬的憑證", "查看或移除尚未辨識出所屬帳號的暫存項目。")
        case .tui: ("互動管理", "開啟 cswap 內建的互動式帳號管理介面。")
        case .watch: ("即時監看", "在 cswap 互動介面持續查看用量。")
        case .config: ("cswap 設定", "查看設定值、檔案位置，或變更個別項目。")
        case .menubar: ("cswap 選單列", "管理 cswap 自己的選單列工具，與 Logos 的選單列圖示分開運作。")
        case .upgrade: ("更新 cswap", "將 cswap 更新至最新版本。")
        case .purge: ("清除所有資料", "清除 cswap 的帳號、備份、設定與選單列服務。")
        case .help: ("使用說明", "查看目前安裝的 cswap 支援的指令。")
        case .version: ("版本資訊", "查看目前安裝的 cswap 版本。")
        }
    }
}

private struct ToolInput {
    private var values: [String: String] = [:]
    private(set) var accounts: [Int] = []
    private(set) var destinations: [Int] = []
    private(set) var forwarded: [String] = []

    subscript(_ id: String) -> String { values[id] ?? "" }
    func enabled(_ id: String) -> Bool { self[id] == "1" }

    init(tool: CswapTool, input: [String: String]) throws {
        let fields = tool.fields(input)
        guard Set(input.keys).isSubset(of: fields.map(\.id)) else {
            throw ToolInputError("此操作不支援部分欄位，請重新選擇。")
        }
        for field in fields {
            let raw = input[field.id] ?? field.defaultValue
            if field.kind == .arguments {
                forwarded = raw.split(whereSeparator: \.isNewline).map(String.init)
                for argument in forwarded { try Self.validateText(argument) }
                continue
            }
            try Self.validateText(raw)
            let value = raw.trimmingCharacters(in: .whitespaces)
            switch field.kind {
            case .account:
                let slot = try Self.slot(value)
                guard !accounts.contains(slot) else { throw ToolInputError("請選擇兩個不同的帳號。") }
                accounts.append(slot)
                values[field.id] = String(slot)
            case .choice(let options):
                guard options.contains(where: { $0.id == value }) else {
                    throw ToolInputError("請重新選擇「\(field.title)」。")
                }
                values[field.id] = value
            case .toggle:
                guard ["1", "0"].contains(value) else { throw ToolInputError("請重新設定「\(field.title)」。") }
                values[field.id] = value
            case .directory, .openFile, .saveFile:
                if raw.isEmpty, [.run, .rc].contains(tool), self["mode"] == "account" { continue }
                guard raw.hasPrefix("/"), field.kind == .directory || !raw.hasSuffix("/") else {
                    throw ToolInputError("請選擇「\(field.title)」。")
                }
                values[field.id] = raw
            case .text where field.id == "slot":
                if value.isEmpty, tool != .move { continue }
                let slot = try Self.slot(value)
                guard !accounts.contains(slot) else { throw ToolInputError("目的編號與目前編號相同。") }
                destinations.append(slot)
                values[field.id] = String(slot)
            case .text:
                guard !value.hasPrefix("-") else { throw ToolInputError("「\(field.title)」不能以減號開頭。") }
                values[field.id] = value
            case .arguments: break
            }
        }
        try validateOptions(tool)
    }

    private static func validateText(_ value: String) throws {
        guard !value.contains(where: { $0.isNewline }), value.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw ToolInputError("每個參數限一行，請移除控制字元。")
        }
        // A Claude argument is still an OS-visible argument, even after the separator.
        let text = value.lowercased().replacingOccurrences(of: "_", with: "-")
        let secret = /--(?:[a-z0-9]+-)*(?:token|api-?key|password|secret)(?:[=\s]|$)/
        let assignment = /(?:token|api-?key|password|secret)"?\s*[:=]/
        guard !text.contains("sk-ant-"), !text.contains("authorization: bearer"),
              !text.contains(secret), !text.contains(assignment) else {
            throw ToolInputError("請勿在參數中輸入權杖、金鑰或密碼。")
        }
    }

    private static func slot(_ value: String) throws -> Int {
        guard let result = Int(value), result > 0, value.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            throw ToolInputError("請指定正整數帳號編號。")
        }
        return result
    }

    private func validateOptions(_ tool: CswapTool) throws {
        if !self["email"].isEmpty, self["email"].wholeMatch(of: /[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/) == nil {
            throw ToolInputError("請輸入完整的電子郵件地址。")
        }
        if !self["alias"].isEmpty || (tool == .alias && self["mode"] == "set") {
            let alias = self[tool == .alias ? "value" : "alias"]
            guard alias.wholeMatch(of: /[a-zA-Z0-9_.-]+/) != nil, !alias.allSatisfy(\.isNumber) else {
                throw ToolInputError("別名限英文字母、數字、底線、句點和連字號，不能全是數字。")
            }
        }
        if self["mode"] == "set" {
            switch tool {
            case .priority: try validate(self["value"], as: .integer(0...1000))
            case .threshold: try validate(self["value"], as: .number(UsageLimits.commonRange))
            case .config:
                guard let setting = ToolSetting.all.first(where: { $0.key == self["key"] }) else {
                    throw ToolInputError("請選擇設定項目。")
                }
                try validate(self["value"], as: setting.value)
            default: break
            }
        }
        if tool == .auto {
            for key in ["threshold", "weeklyThreshold", "interval", "cooldown"] where !self[key].isEmpty {
                let suffix = key == "interval" || key == "cooldown" ? "Seconds" : ""
                if let setting = ToolSetting.all.first(where: { $0.key == "autoswitch." + key + suffix }) {
                    try validate(self[key], as: setting.value)
                }
            }
        }
        if !self["model"].isEmpty { try validate(self["model"], as: .models) }
        if !self["hours"].isEmpty { try validate(self["hours"], as: .number(0.1...192)) }
        if !self["limit"].isEmpty { try validate(self["limit"], as: .integer(0...Int.max)) }
        if !self["hold"].isEmpty { try validate(self["hold"], as: .number(0...Double.greatestFiniteMagnitude)) }
        if self["mode"] == "purge", self["entry"].isEmpty { throw ToolInputError("請輸入項目識別碼。") }
        if enabled("json") && enabled("tokenStatus") { throw ToolInputError("權杖狀態與 JSON 只能選一項。") }
    }

    private func validate(_ value: String, as type: ToolSetting.Value) throws {
        switch type {
        case .integer(let range):
            guard let integer = Int(value), value.allSatisfy({ $0.isASCII && $0.isNumber }), range.contains(integer) else {
                throw ToolInputError(range.upperBound == Int.max ? "請輸入非負整數。" : "請輸入 \(range.lowerBound) 到 \(range.upperBound) 的整數。")
            }
        case .number(let range):
            guard let number = Double(value), number.isFinite, range.contains(number),
                  value.wholeMatch(of: /(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)/) != nil else {
                throw ToolInputError(range.upperBound == Double.greatestFiniteMagnitude
                    ? "請輸入非負秒數。" : "請輸入 \(range.lowerBound) 到 \(range.upperBound) 的數值。")
            }
        case .models:
            for entry in value.components(separatedBy: ",") {
                let name = entry.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, !name.hasPrefix("-") else { throw ToolInputError("請以逗號分隔模型名稱。") }
            }
        case .bool, .choice: break  // Validated against the selected setting's visible choices.
        }
    }
}

extension CswapTool {
    func request(_ values: [String: String]) throws -> ToolRequest {
        let form = try ToolInput(tool: self, input: values)
        let mode = form["mode"]
        let account = form["account"]
        let slot = form["slot"]
        let path = form["path"]
        var args = [verb]
        var directory: URL?
        var prompt: String?
        var limitChange: UsageLimits.Change?

        func option(_ id: String, _ flag: String) {
            if !form[id].isEmpty { args += [flag, form[id]] }
        }
        func flag(_ id: String, _ flag: String) {
            if form.enabled(id) { args.append(flag) }
        }
        func override(_ id: String, _ name: String) {
            if form[id] == "yes" { args.append("--" + name) }
            if form[id] == "no" { args.append("--no-" + name) }
        }

        switch self {
        case .login, .relogin:
            if self == .relogin { args.append(account) }
            flag("browser", "--browser")
            flag("sso", "--sso")
            option("email", "--email")
            option("alias", "--alias")
        case .add, .addToken:
            option("slot", "--slot")
            option("alias", "--alias")
            option("email", "--email")
            if !slot.isEmpty { prompt = "將登入寫入 #\(slot)，可能覆寫這個編號原有的登入資料。" }
        case .remove, .disable, .enable:
            args.append(account)
            prompt = "帳號 #\(account) 將\(self == .remove ? "從 cswap 移除，並刪除備份" : self == .disable ? "暫停參與輪替" : "重新加入輪替")。"
        case .swap:
            args += [account, form["otherAccount"]]
            prompt = "交換 #\(account) 與 #\(form["otherAccount"])。往後使用這兩個編號會指向不同帳號。"
        case .move:
            args += [account, slot]
            prompt = "將 #\(account) 移至 #\(slot)。若目的編號已使用，兩個帳號會交換編號。"
        case .list:
            flag("usableFirst", "--usable-first")
            flag("tokenStatus", "--token-status")
        case .threshold, .priority, .alias:
            if mode != "list" {
                args += [account, mode == "set" ? form["value"] : "--unset"]
                prompt = mode == "set"
                    ? "將 #\(account) 的\(title)設為「\(form["value"])」。"
                    : "移除 #\(account) 的\(title)設定。"
                if self == .threshold, let number = form.accounts.first {
                    limitChange = .account(number, mode == "set" ? Double(form["value"]) : nil)
                    prompt = mode == "set"
                        ? "將帳號 #\(number) 的自動切換門檻設為已用 \(form["value"])%。另設的每週上限會優先套用。"
                        : "移除帳號 #\(number) 的個別門檻，改用共用上限。"
                }
            }
        case .tokens:
            option("hours", "--hours")
            option("limit", "--limit")
        case .switchAccount:
            if mode == "account" {
                args.append(account)
                flag("force", "--force")
                prompt = form.enabled("force")
                    ? "強制切換共用登入至 #\(account)，目前的登入不會先備份，可能遺失。"
                    : "將共用登入切換至 #\(account)，所有使用預設登入的工具都會受影響。"
            } else {
                if mode != "next" {
                    args += ["--strategy", mode]
                    option("model", "--model")
                }
                let target = mode == "next" ? "下一個帳號" : mode == "best" ? "剩餘額度最多的帳號" : "下一個可用帳號"
                prompt = "將共用登入切換至\(target)，由 cswap 挑選。所有使用預設登入的工具都會受影響。"
            }
        case .auto:
            if mode == "preview" || mode == "once" { args.append("--once") }
            if mode == "preview" || mode == "dry-run" {
                args.append("--dry-run")
            } else {
                prompt = mode == "once"
                    ? "檢查一次額度，必要時自動切換共用登入。"
                    : "持續檢查額度並自動切換共用登入，直到你中斷為止。"
                if form["includeApiKeys"] != "no" { prompt? += "若允許使用 API 金鑰，可能按用量計費。" }
            }
            option("threshold", "--threshold")
            option("weeklyThreshold", "--weekly-threshold")
            option("interval", "--interval")
            option("cooldown", "--cooldown")
            if form["strategy"] != "default" { option("strategy", "--strategy") }
            option("model", "--model")
            override("includeApiKeys", "include-api-key-accounts")
        case .run, .rc:
            if !account.isEmpty { args.append(account) }
            if !form["directory"].isEmpty { directory = URL(fileURLWithPath: form["directory"], isDirectory: true) }
            option("name", "--name")
            flag("continue", "--continue")
            flag("worktree", "--worktree")
            flag("noShare", "--no-share")
            override("history", "share-history")
            flag("requireSession", "--require-session")
            if !form.forwarded.isEmpty { args += ["--"] + form.forwarded }
            if self == .rc || form["history"] == "yes" {
                let target = account.isEmpty ? "資料夾「\(form["directory"])」對應的帳號" : "帳號 #\(account)"
                prompt = "以\(target)\(self == .rc ? "啟動遠端控制" : "執行 Claude Code")。"
                if form["history"] != "no" { prompt? += "若開啟共用紀錄，其他帳號也能讀取對話。" }
            }
        case .desktop:
            if mode != "list" { args.append(account) }
            if mode == "delete" {
                args.append("--delete")
                prompt = "刪除 #\(account) 的 Claude Desktop 資料夾，包含視窗登入與對話清單。"
            }
        case .map:
            if mode == "set" {
                args += [account, form["directory"]]
                prompt = "將「\(form["directory"])」對應至 #\(account)，取代原有對應。"
            }
        case .unmap:
            args.append(form["directory"])
            prompt = "移除「\(form["directory"])」的帳號對應。"
        case .export:
            args.append(path)
            option("account", "--account")
            flag("full", "--full")
            let scope = account.isEmpty ? "全部帳號" : "帳號 #\(account)"
            prompt = "將\(scope)的登入資料\(form.enabled("full") ? "與完整設定" : "")匯出至「\(path)」，請妥善保管備份。"
        case .importAccounts:
            args.append(path)
            flag("force", "--force")
            prompt = "從「\(path)」匯入帳號。\(form.enabled("force") ? "會覆寫現有的同名帳號與登入資料。" : "保留現有帳號。")"
        case .importUsage:
            args.append(path)
            option("hold", "--hold")
            prompt = "採用「\(path)」裡較新的用量紀錄，這些資料會影響輪替判斷。"
        case .unclaimed:
            if mode == "purge" {
                args += ["--purge", form["entry"]]
                prompt = "刪除未歸屬的憑證「\(form["entry"])」，之後可能需要重新登入。"
            }
        case .config:
            if mode != "list" { args.append(mode) }
            if !form["key"].isEmpty { args.append(form["key"]) }
            if mode == "set" || mode == "unset", let setting = ToolSetting.all.first(where: { $0.key == form["key"] }) {
                if mode == "set" { args.append(form["value"]) }
                prompt = mode == "set"
                    ? "將 cswap 的「\(setting.title)」設為「\(form["value"])」。"
                    : "移除 cswap 的「\(setting.title)」設定，恢復上層設定或預設值。"
                let value = mode == "set" ? Double(form["value"]) : nil
                if setting.key == UsageLimits.commonKey {
                    limitChange = .common(value)
                    prompt = mode == "set"
                        ? "將共用上限設為已用 \(form["value"])%。有個別設定的帳號會保留原本門檻。"
                        : "移除共用上限設定，恢復 cswap 的上層設定或預設值。"
                } else if setting.key == UsageLimits.weeklyKey {
                    limitChange = .weekly(value)
                    prompt = mode == "set"
                        ? "將所有帳號的每週上限設為已用 \(form["value"])%，包含納入輪替的模型週額度。"
                        : "移除每週上限設定。沒有上層設定時，週額度會沿用各帳號的門檻。"
                }
            }
        case .menubar:
            switch mode {
            case "status": args.append("--service-status")
            case "uninstall":
                args.append("--uninstall-service")
                prompt = "停止 cswap 選單列並移除登入時啟動的服務。"
            case "foreground":
                args.append("--foreground")
                prompt = "啟動 cswap 選單列前景程序。若已設定自動輪替，可能變更共用登入。"
            default:
                if mode == "install" { args.append("--install-service") }
                override("autoSwitch", "auto-switch")
                prompt = "啟動 cswap 選單列服務，首次使用或重新安裝時會設為登入時啟動。"
                if form["autoSwitch"] == "yes" { prompt? += "會啟用自動輪替並變更共用登入。" }
                if form["autoSwitch"] == "no" { prompt? += "會停用自動輪替。" }
            }
        case .upgrade: prompt = "更新本機安裝的 cswap，取代目前版本。"
        case .purge: prompt = "永久刪除本機所有 cswap 帳號、備份與設定，並移除 cswap 選單列服務。"
        case .help, .version, .status, .tui, .watch: break
        }
        flag("json", "--json")
        return ToolRequest(tool: self, arguments: args, directory: directory, requiredSlots: form.accounts,
                           destinationSlots: form.destinations, confirmation: prompt, limitChange: limitChange)
    }
}
