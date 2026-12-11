import Foundation

struct CangjieStep: Identifiable {
    let id = UUID()
    let index: Int
    let key: Character
    let radical: String
    let role: String
    let isSucheng: Bool
    let hint: String
}

struct CangjieEntry: Identifiable {
    let id = UUID()
    let char: String
    let cjCode: String
    let suchengCode: String
    let radicals: String
    let structureType: String
    let steps: [CangjieStep]
}

enum CangjieEngine {
    static let keyToRadical: [Character: String] = [
        "A": "日", "B": "月", "C": "金", "D": "木", "E": "水", "F": "火", "G": "土",
        "H": "竹", "I": "戈", "J": "十", "K": "大", "L": "中", "M": "一", "N": "弓",
        "O": "人", "P": "心", "Q": "手", "R": "口", "S": "尸", "T": "廿", "U": "山",
        "V": "女", "W": "田", "X": "難", "Y": "卜", "Z": "重"
    ]

    static let radicalHints: [Character: String] = [
        "A": "日、曰、巴", "B": "月、冂、爫、冖", "C": "金、八、丷、儿", "D": "木、寸、皮",
        "E": "水、氵、又", "F": "火、灬、小、光", "G": "土、士", "H": "竹、丿、彳、禾",
        "I": "戈、丶、广、厶", "J": "十、宀、艹", "K": "大、乂、病部", "L": "中、丨、衤、书",
        "M": "一、厂、工、石", "N": "弓、乙、フ、了", "O": "人、亻、入、丘", "P": "心、忄、匕、七",
        "Q": "手、扌、夫", "R": "口", "S": "尸、匚、己、司", "T": "廿、艹、並、业",
        "U": "山、凵、乚", "V": "女、ㄑ、巛、衣", "W": "田、囗、母", "X": "難（特殊字形）",
        "Y": "卜、辶、言、文", "Z": "重（特殊連體）"
    ]

    // 內置香港高頻常用字及易錯字倉頡碼庫
    static let commonDict: [String: String] = [
        "的": "HAPI", "一": "M", "是": "AMYO", "不": "MF", "了": "NN", "在": "KLG", "人": "O", "有": "KB",
        "我": "HQI", "他": "OPD", "這": "YYMR", "個": "OWJR", "們": "OAN", "中": "L", "來": "DOO", "上": "YM",
        "大": "K", "為": "IKNF", "和": "HDR", "國": "WIRM", "地": "GPD", "到": "MGLN", "以": "VIO", "說": "YRCRU",
        "時": "AGDI", "要": "MWV", "就": "YFIKU", "出": "UU", "會": "OMWA", "可": "MNR", "也": "PD", "你": "ONF",
        "對": "TGDI", "生": "HQM", "能": "IBPP", "而": "MBLL", "子": "ND", "那": "SQNL", "得": "HOAMI", "於": "YSOY",
        "著": "TJKA", "下": "MY", "自": "HBU", "之": "INO", "年": "OQ", "過": "YBBR", "發": "NONHE", "後": "HOIVE",
        "作": "OHS", "里": "WG", "用": "BQ", "道": "YTHU", "行": "HOMMN", "所": "HSHML", "然": "BKF", "家": "JMSO",
        "種": "HDHJG", "事": "JLLN", "成": "IHS", "方": "YHS", "多": "NINI", "經": "VFMVM", "麼": "IDVI", "去": "GI",
        "法": "EGI", "學": "HBND", "如": "VR", "都": "JANL", "同": "BMR", "現": "MGBUU", "當": "FBRW", "沒": "EHNE",
        "動": "HGKS", "面": "MWYL", "起": "GORU", "看": "HQBU", "定": "JMYO", "天": "MK", "分": "CSH", "還": "YWMV",
        "進": "YOG", "好": "VND", "小": "NC", "部": "YRNL", "其": "TMC", "些": "YMPMM", "主": "YG", "樣": "DTGE",
        "理": "MGWG", "心": "P", "她": "VPD", "本": "DM", "前": "TBLN", "開": "ANMT", "但": "OAM", "因": "WK",
        "只": "RC", "從": "HOO", "想": "DBUP", "實": "JWJC", "日": "A", "軍": "BJJ", "者": "JKA", "意": "YTAP",
        "無": "OTF", "力": "KS", "它": "JP", "與": "HXYC", "長": "SMV", "把": "QAU", "機": "DVII", "十": "J",
        "民": "RVP", "第": "HNLH", "公": "CI", "此": "YMP", "已": "SU", "工": "M", "使": "OJLK", "情": "PQMB",
        "明": "AB", "性": "PHQM", "知": "OKR", "全": "OMG", "三": "MMM", "又": "NK", "關": "ANVII", "點": "WFYR",
        "正": "MYLM", "業": "TCTD", "外": "NIY", "將": "VMBSI", "兩": "MLOB", "高": "YRBR", "間": "ANA", "由": "LW",
        "很": "HOAV", "最": "ASJE", "重": "HJWG", "並": "TTC", "物": "HQPHH", "手": "Q", "應": "IOGP", "戰": "RJI",
        "向": "HBR", "頭": "MTMBC", "文": "YK", "體": "BBTWT", "政": "MMOK", "美": "TGK", "相": "DBU", "被": "LDHE",
        "利": "HDLN", "什": "OJ", "二": "MM", "等": "HGDI", "產": "YHHQM", "或": "IRM", "新": "YDHML", "制": "BNLN",
        "加": "KSR", "世": "PT", "氣": "ONFD", "度": "ITE", "反": "HE", "代": "OIP", "合": "OMR", "龍": "YBYSP",
        "鳳": "HNHAF", "龜": "NXU", "鬱": "DDHUH", "響": "YLRPA", "灣": "EVFN", "港": "ETCU", "香": "HDA"
    ]

    private static var cachedFullDict: [String: String]?

    static var fullDict: [String: String] {
        if let loaded = cachedFullDict { return loaded }
        var map = commonDict
        if let url = Bundle.main.url(forResource: "cangjie5", withExtension: "txt"),
           let raw = try? String(contentsOf: url, encoding: .utf8) {
            var inBody = false
            for line in raw.split(whereSeparator: \.isNewline) {
                if line == "..." { inBody = true; continue }
                if !inBody && (line.hasPrefix("---") || line.contains(":")) { continue }
                if line.hasPrefix("#") { continue }
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 && parts[0].count == 1 {
                    let ch = String(parts[0]), code = String(parts[1]).uppercased()
                    if map[ch] == nil { map[ch] = code }
                }
            }
        }
        cachedFullDict = map
        return map
    }

    static func lookup(text: String) -> [CangjieEntry] {
        let activeDict = fullDict
        return text.compactMap { ch in
            let s = String(ch)
            guard let code = activeDict[s] else { return nil }
            let sc = code.count <= 2 ? code : "\(code.first!)\(code.last!)"
            let rads = code.compactMap { keyToRadical[$0] }.joined(separator: " ")
            let chars = Array(code)
            let steps: [CangjieStep] = chars.enumerated().map { idx, k in
                let role = chars.count == 1 ? "單碼全取" : (idx == 0 ? "字首・首碼" : (idx == chars.count - 1 ? "字身・尾碼" : (chars.count >= 4 && idx == 1 ? "字首・尾碼" : "字身・次碼")))
                return CangjieStep(index: idx + 1, key: k, radical: keyToRadical[k] ?? "", role: role, isSucheng: idx == 0 || idx == chars.count - 1, hint: radicalHints[k] ?? "")
            }
            return CangjieEntry(char: s, cjCode: code, suchengCode: sc, radicals: rads, structureType: chars.count <= 2 ? "連體字（直接取首尾碼）" : "分體字（先拆字首，再拆字身）", steps: steps)
        }
    }

    static func randomQuizItem() -> CangjieEntry {
        let key = commonDict.keys.randomElement() ?? "港"
        return lookup(text: key).first!
    }
}
// MARK: - 兼容橋接層（對接 CangjieView 介面）
extension CangjieEntry {
    var code: String { cjCode }
}

enum CangjieDictionary {
    static func lookup(query: String) -> [CangjieEntry] {
        CangjieEngine.lookup(text: query)
    }

    static func keyToRoot(_ key: Character) -> String {
        CangjieEngine.keyToRadical[Character(key.uppercased())] ?? String(key)
    }

    static func quickCode(for code: String) -> String {
        let up = code.uppercased()
        guard up.count > 2, let f = up.first, let l = up.last else { return up }
        return "\(keyToRoot(f))\(keyToRoot(l)) (\(f)\(l))"
    }
}