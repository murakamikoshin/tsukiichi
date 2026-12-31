import Foundation

/// だれの記録か。最初の1枚の呼び名と、ラベルの付け方(「生後3ヶ月」「2周年」)が変わる
enum Kind: String, Codable, CaseIterable, Identifiable {
    case kid, pet, pair, other
    var id: String { rawValue }
    var name: String {
        switch self {
        case .kid: return "こども"
        case .pet: return "ペット"
        case .pair: return "ふたり"
        case .other: return "そのほか"
        }
    }
    var startLabel: String {
        switch self {
        case .kid: return "誕生の日"
        case .pet: return "おむかえの日"
        case .pair: return "はじまりの日"
        case .other: return "スタートの日"
        }
    }
    /// 表紙の色の初期値
    var defaultCover: String {
        switch self {
        case .kid: return "ochre"
        case .pet: return "slate"
        case .pair: return "wine"
        case .other: return "green"
        }
    }
}

/// 撮る間隔。Web 版と同じ記号(w1, m1 …)で保存する
enum Interval: String, Codable, CaseIterable, Identifiable {
    case w1, m1, m3, m6, y1, d100
    var id: String { rawValue }
    var name: String {
        switch self {
        case .w1: return "毎週"
        case .m1: return "毎月"
        case .m3: return "3ヶ月ごと"
        case .m6: return "半年ごと"
        case .y1: return "毎年"
        case .d100: return "100日ごと"
        }
    }
    /// 日数で進む間隔なら日数、月で進むなら nil
    var days: Int? {
        switch self {
        case .w1: return 7
        case .d100: return 100
        default: return nil
        }
    }
    var months: Int {
        switch self {
        case .m1: return 1
        case .m3: return 3
        case .m6: return 6
        case .y1: return 12
        default: return 0
        }
    }
}

struct Album: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var kind: Kind
    var iv: Interval
    /// はじまりの日。年月日だけ
    var year: Int
    var month: Int
    var day: Int
    var created: Date
    /// 枠番号 → ひとことメモ。写真がある枠だけ入る
    var shots: [Int: String] = [:]
    /// 表紙の色(Palette.covers の id)。古いデータには無いので、無ければ種類ごとの色
    var cover: String?
}

struct Slot: Identifiable, Equatable {
    let k: Int
    let date: Date
    let isToday: Bool
    var id: Int { k }
}

enum Cal {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    static func today() -> Date { cal.startOfDay(for: Date()) }

    static func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d)) ?? Date()
    }

    static func days(from a: Date, to b: Date) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    static func slash(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)/\(c.month ?? 0)/\(c.day ?? 0)"
    }

    /// フィルムカメラの日付: 26 12 19。7セグメントの書体 DSEG7 では「!」が、消灯している1けた分の空き
    static func stamp(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        func seg(_ n: Int) -> String { n < 10 ? "!\(n)" : "\(n)" }
        return String(format: "%02d", (c.year ?? 0) % 100) + " " + seg(c.month ?? 0) + " " + seg(c.day ?? 0)
    }
}

extension Album {
    var startDate: Date { Cal.date(year, month, day) }
    var coverID: String { cover ?? kind.defaultCover }

    /// k 番目の枠の日。月で進むときは月末をはみ出さない(1/31 の1ヶ月後は 2/28)
    func slotDate(_ k: Int) -> Date {
        if let n = iv.days {
            return Cal.cal.date(byAdding: .day, value: k * n, to: startDate) ?? startDate
        }
        return Cal.cal.date(byAdding: .month, value: k * iv.months, to: startDate) ?? startDate
    }

    func slotLabel(_ k: Int) -> String {
        if k == 0 { return kind.startLabel }
        if iv == .w1 { return "\(k)週目" }
        if let n = iv.days { return "\(k * n)日" }
        let m = k * iv.months, y = m / 12, r = m % 12
        if kind == .kid || kind == .pet {
            if y > 0 && r == 0 { return "\(y)歳" }
            if y > 0 { return "\(y)歳\(r)ヶ月" }
            return (kind == .kid ? "生後" : "") + "\(r)ヶ月"
        }
        if y > 0 && r == 0 { return "\(y)周年" }
        if y > 0 { return "\(y)年\(r)ヶ月" }
        return "\(r)ヶ月"
    }

    /// 「今日は生後3ヶ月の日」。はじまりの日・週・日数の枠は、そのままだと「の日」が重なるので言い方を変える
    func dueText(_ k: Int) -> String {
        if k == 0 { return "今日は\(kind.startLabel)" }
        if iv == .w1 { return "今日は\(slotLabel(k))" }
        if iv.days != nil { return "今日は\(slotLabel(k))目" }
        return "今日は\(slotLabel(k))の日"
    }

    /// 今日までに来た枠(古い順)
    func pastSlots(today: Date = Cal.today()) -> [Slot] {
        var out: [Slot] = []
        var k = 0
        while k < 1200 {
            let d = slotDate(k)
            if d > today { break }
            out.append(Slot(k: k, date: d, isToday: d == today))
            k += 1
        }
        return out
    }

    /// 次に来る枠
    func nextSlot(today: Date = Cal.today()) -> Slot {
        let k = pastSlots(today: today).count
        return Slot(k: k, date: slotDate(k), isToday: false)
    }

    /// 今日が撮る日で、まだ撮っていない枠
    func dueSlot(today: Date = Cal.today()) -> Slot? {
        pastSlots(today: today).last(where: { $0.isToday && shots[$0.k] == nil })
    }

    var shotKeys: [Int] { shots.keys.sorted() }
}
