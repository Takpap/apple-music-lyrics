import Foundation

enum ResolvedAppLanguage {
    case zhHans
    case zhHant
    case en
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case zhHans
    case zhHant
    case en

    var id: String { rawValue }

    var resolved: ResolvedAppLanguage {
        switch self {
        case .zhHans:
            return .zhHans
        case .zhHant:
            return .zhHant
        case .en:
            return .en
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
            if preferred.contains("zh-hant")
                || preferred.contains("zh-tw")
                || preferred.contains("zh-hk")
                || preferred.contains("zh-mo") {
                return .zhHant
            }
            if preferred.hasPrefix("zh") {
                return .zhHans
            }
            return .en
        }
    }

    var title: String {
        switch self {
        case .system:
            return L("跟随系统", "System")
        case .zhHans:
            return "简体中文"
        case .zhHant:
            return "繁體中文"
        case .en:
            return "English"
        }
    }
}

private let hansToHantTransform = StringTransform(rawValue: "Hans-Hant")

private let traditionalOverrides: [(String, String)] = [
    ("在访达中显示", "在 Finder 中顯示"),
    ("偏好设置", "偏好設定"),
    ("系统设置", "系統設定"),
    ("设置", "設定"),
    ("默认", "預設"),
    ("字号", "字體大小"),
    ("刷新", "重新整理"),
    ("鼠标穿透", "滑鼠穿透"),
    ("隐私与安全性", "隱私權與安全性"),
    ("自动化", "自動化"),
    ("纯文本", "純文字"),
    ("诊断日志", "診斷日誌"),
    ("软件更新", "軟體更新"),
    ("下载文件夹", "下載項目資料夾"),
    ("“下载”文件夹", "「下載項目」資料夾")
]

func L(_ zh: String, _ en: String) -> String {
    switch AppPreferences.appLanguage.resolved {
    case .zhHans:
        return zh
    case .en:
        return en
    case .zhHant:
        var text = zh
        for (simplified, traditional) in traditionalOverrides {
            if text.contains(simplified) {
                text = text.replacingOccurrences(of: simplified, with: traditional)
            }
        }
        return text.applyingTransform(hansToHantTransform, reverse: false) ?? text
    }
}
