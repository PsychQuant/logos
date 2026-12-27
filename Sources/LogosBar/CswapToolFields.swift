import Foundation

struct ToolOption: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
}

struct ToolField: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case account, text(String), choice([ToolOption]), toggle, directory, openFile, saveFile, arguments
    }

    let id: String
    let title: String
    let kind: Kind
    let defaultValue: String

    private init(_ id: String, _ title: String, _ kind: Kind, _ value: String = "") {
        self.id = id
        self.title = title
        self.kind = kind
        defaultValue = value
    }

    static func choice(_ id: String, _ title: String, _ choices: [(String, String)]) -> Self {
        let options = choices.map { ToolOption(id: $0.0, title: $0.1) }
        return Self(id, title, .choice(options), options.first?.id ?? "")
    }

    static func toggle(_ id: String, _ title: String, enabled: Bool = false) -> Self {
        Self(id, title, .toggle, enabled ? "1" : "0")
    }

    static func text(_ id: String, _ title: String, _ hint: String = "選填") -> Self {
        Self(id, title, .text(hint))
    }

    static let account = Self("account", "帳號", .account)
    static let otherAccount = Self("otherAccount", "另一個帳號", .account)
    static let directory = Self("directory", "資料夾", .directory)
    static let sessionDirectory = Self("directory", "工作資料夾（選填）", .directory)
    static let open = Self("path", "開啟檔案", .openFile)
    static let save = Self("path", "儲存位置", .saveFile)
    static let arguments = Self("arguments", "Claude 參數（每行一個，請勿輸入密碼或金鑰）", .arguments)
    static let json = Self.toggle("json", "以 JSON 顯示")
    static let alias = Self.text("alias", "別名", "選填，英數字或 . _ -")
    static let slot = Self.text("slot", "指定編號", "留空由 cswap 分配")
    static let email = Self.text("email", "電子郵件", "選填，name@example.com")
    static let model = Self.text("model", "指定模型", "選填，例 Fable,Opus 或 all")
}

private let strategies = [
    ("best", "剩餘額度最多"), ("weekly-first", "優先選擇每週額度最早重置者"),
    ("consume-first", "主動使用最早重置的帳號"), ("priority-consume-first", "依優先順序，再看重置時間"),
]

/// The keys and bounds mirror the public cswap 1.7.0 settings.
struct ToolSetting: Sendable {
    enum Value: Sendable {
        case number(ClosedRange<Double>), integer(ClosedRange<Int>), choice([(String, String)]), bool, models
    }

    let key: String
    let title: String
    let value: Value

    private init(_ key: String, _ title: String, _ value: Value) {
        self.key = key
        self.title = title
        self.value = value
    }

    static let all: [Self] = [
        .init(UsageLimits.commonKey, "一般切換門檻（%）", .number(UsageLimits.commonRange)),
        .init(UsageLimits.weeklyKey, "每週切換門檻（%）", .number(UsageLimits.weeklyRange)),
        .init("autoswitch.intervalSeconds", "檢查間隔（秒）", .number(15...3600)),
        .init("autoswitch.cooldownSeconds", "切換間隔（秒）", .number(0...86400)),
        .init("autoswitch.hysteresisPct", "切換所需的額度差距（百分點）", .number(0...50)),
        .init("autoswitch.strategy", "輪替策略", .choice(strategies)),
        .init("autoswitch.includeApiKeyAccounts", "允許輪替至按用量計費的帳號", .bool),
        .init("autoswitch.unhealthyTicks", "連續檢查失敗次數上限", .integer(1...100)),
        .init("autoswitch.model", "納入輪替判斷的模型", .models),
        .init("claude.disableAccountDialog", "略過切換確認並讓新帳號接續對話", .bool),
        .init("ui.theme", "介面主題", .choice([("auto", "自動"), ("light", "淺色"), ("dark", "深色")])),
        .init("ui.orgTag", "顯示組織", .choice([("auto", "自動"), ("on", "一律顯示"), ("off", "隱藏")])),
        .init("run.shareHistory", "跨帳號共用對話紀錄", .bool),
        .init("updates.check", "檢查新版 cswap", .bool),
        .init("usage.headerProbe", "用 Haiku 查詢權杖用量（會消耗額度）", .bool),
        .init("usage.fableProbe", "同時查詢 Fable 用量（會消耗額度）", .bool),
        .init("usage.requestLog", "由 cswap 記錄用量查詢與帳號編號", .bool),
    ]

    var field: ToolField {
        switch value {
        case .choice(let choices): .choice("value", "設定值", choices)
        case .bool: .choice("value", "設定值", [("false", "關閉"), ("true", "開啟")])
        case .number(let bounds): .text("value", "設定值", "\(bounds.lowerBound)–\(bounds.upperBound)")
        case .integer(let bounds): .text("value", "設定值", "\(bounds.lowerBound)–\(bounds.upperBound) 的整數")
        case .models: .text("value", "模型名稱", "例 Fable,Opus 或 all")
        }
    }
}

extension CswapTool {
    func fields(_ values: [String: String]) -> [ToolField] {
        var fields: [ToolField] = []
        func mode(_ choices: [(String, String)]) -> String {
            let field = ToolField.choice("mode", "操作", choices)
            fields.append(field)
            return values["mode"] ?? field.defaultValue
        }

        let override = [("default", "沿用設定"), ("yes", "開啟"), ("no", "關閉")]
        switch self {
        case .login, .relogin:
            fields = [
                self == .login ? .email : .account,
                .choice("browser", "登入方式", [("0", "手動開啟連結"), ("1", "預設瀏覽器")]),
                .toggle("sso", "使用單一登入（SSO）"), .alias,
            ]
        case .add: fields = [.alias, .slot]
        case .addToken: fields = [.email, .slot]
        case .remove, .enable, .disable: fields = [.account]
        case .swap: fields = [.account, .otherAccount]
        case .move: fields = [.account, .text("slot", "目的編號", "請輸入正整數")]
        case .list:
            fields = [.toggle("usableFirst", "可用帳號優先"), .toggle("tokenStatus", "顯示權杖狀態"), .json]
        case .status: fields = [.json]
        case .alias, .priority, .threshold:
            let action = mode([("list", "列出全部"), ("set", "設定"), ("unset", "移除設定")])
            if action != "list" { fields.append(.account) }
            if action == "set" {
                switch self {
                case .alias: fields.append(.text("value", "別名", "英數字或 . _ -，不可全是數字"))
                case .priority: fields.append(.text("value", "優先順序", "0–1000 的整數，數字越大越優先"))
                default: fields.append(.text("value", "切換門檻（%）", "40–99.9"))
                }
            }
        case .tokens:
            fields = [.text("hours", "回溯時數", "0.1–192，預設 24"), .text("limit", "列出最近幾筆", "預設 25，0 只顯示總計"), .json]
        case .switchAccount:
            let action = mode([("account", "指定帳號"), ("next", "下一個帳號"),
                               ("best", "剩餘額度最多"), ("next-available", "下一個可用帳號")])
            if action == "account" { fields += [.account, .toggle("force", "強制套用，略過目前登入的備份")] }
            if action == "best" || action == "next-available" { fields.append(.model) }
            fields.append(.json)
        case .auto:
            _ = mode([("preview", "試算一次"), ("dry-run", "持續試算"), ("once", "執行一次"), ("loop", "持續輪替")])
            fields += [
                .choice("strategy", "輪替策略", [("default", "沿用設定")] + strategies),
                .text("threshold", "一般門檻（%）", "40–99.9"), .text("weeklyThreshold", "每週門檻（%）", "50–99.9"),
                .text("interval", "檢查間隔（秒）", "15–3600"), .text("cooldown", "切換間隔（秒）", "0–86400"),
                .model, .choice("includeApiKeys", "允許按用量計費的帳號", override), .json,
            ]
        case .run, .rc:
            if mode([("account", "指定帳號"), ("mapped", "依資料夾對應")]) == "account" {
                fields += [.account, .sessionDirectory]
            } else { fields.append(.directory) }
            if self == .rc {
                fields += [.text("name", "工作階段名稱"), .toggle("continue", "接續上次連線"),
                           .toggle("worktree", "每次使用獨立的 Git 工作目錄")]
            }
            fields += [.toggle("noShare", "不共用設定與指令"), .choice("history", "共用對話紀錄", override),
                       .toggle("requireSession", "必須使用獨立登入"), .arguments]
        case .desktop:
            if mode([("list", "列出視窗"), ("open", "開啟視窗"), ("delete", "刪除視窗資料")]) != "list" {
                fields.append(.account)
            }
        case .map:
            if mode([("list", "列出對應"), ("set", "指定帳號")]) == "set" { fields += [.account, .directory] }
        case .unmap: fields = [.directory]
        case .export:
            if mode([("account", "單一帳號"), ("all", "全部帳號")]) == "account" { fields.append(.account) }
            fields += [.save, .toggle("full", "包含完整的 Claude 設定檔")]
        case .importAccounts: fields = [.open, .toggle("force", "覆寫現有帳號")]
        case .importUsage: fields = [.open, .text("hold", "暫停本機查詢（秒）", "選填，0 取消暫停")]
        case .unclaimed:
            if mode([("list", "列出項目"), ("purge", "刪除指定項目")]) == "purge" {
                fields.append(.text("entry", "項目識別碼", "從清單複製識別碼"))
            }
        case .config:
            let action = mode([("list", "列出設定"), ("get", "查詢"), ("set", "設定"), ("unset", "移除設定"), ("path", "顯示檔案位置")])
            if ["get", "set", "unset"].contains(action) {
                let keys = ToolField.choice("key", "項目", ToolSetting.all.map { ($0.key, $0.title) })
                fields.append(keys)
                if action == "set", let setting = ToolSetting.all.first(where: { $0.key == (values["key"] ?? keys.defaultValue) }) {
                    fields.append(setting.field)
                }
            }
            if action == "list" || action == "get" { fields.append(.json) }
        case .menubar:
            let action = mode([("status", "查看服務狀態"), ("start", "啟動服務"), ("install", "安裝並登入時啟動"),
                               ("uninstall", "停止並移除服務"), ("foreground", "在前景執行")])
            if action == "start" || action == "install" {
                fields.append(.choice("autoSwitch", "自動輪替", override))
            }
        case .help, .version, .tui, .watch, .upgrade, .purge: break
        }
        return fields
    }
}
