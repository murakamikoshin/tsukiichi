import XCTest

/// シミュレーターでアプリをひととおり動かす。
/// 見ること: 落ちないこと、写真を選んで保存できること、タイムラプスと見くらべが開くこと、Pro の購入と復元のボタンが出て、
/// 押すと App Store の手続き(サインイン)まで進むこと。値段は本物の App Store から読んでいる。
/// サインインが要るので、買い終わるところまではここでは確かめられない(TestFlight で確かめる)。
/// ついでに、ストアに出すスクショと、Pro の審査用の画像を撮る。
/// 画像と記録(log.txt)は Mac 側の ~/tsukiichi-shots に書く(GitHub Actions の ui-check.yml がそこから拾う)。
/// 見本の写真は ci/demo の絵(このリポジトリで描いたもの)。アプリの書類フォルダに直接置く。
final class WalkTests: XCTestCase {
    static let outDir: URL = {
        let env = ProcessInfo.processInfo.environment
        let home = env["SIMULATOR_HOST_HOME"] ?? NSHomeDirectory()
        let d = URL(fileURLWithPath: home).appendingPathComponent("tsukiichi-shots", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    var problems: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = true
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
    }

    // MARK: 道具

    func log(_ s: String) {
        let line = s + "\n"
        let url = Self.outDir.appendingPathComponent("log.txt")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(line.data(using: .utf8)!)
            try? h.close()
        } else {
            try? line.data(using: .utf8)!.write(to: url)
        }
        print("WALK " + s)
    }

    func bad(_ s: String) {
        problems.append(s)
        log("NG  " + s)
    }

    func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: Self.outDir.appendingPathComponent(name + ".png"))
    }

    /// 画面の部品の一覧を書き出す(見つからなかったときに、あとで原因を調べるため)
    func dump(_ name: String, _ target: XCUIApplication? = nil) {
        let text = (target ?? app).debugDescription
        try? text.data(using: .utf8)?.write(to: Self.outDir.appendingPathComponent("tree_" + name + ".txt"))
        shot("ng_" + name)
    }

    @discardableResult
    func see(_ el: XCUIElement, _ name: String, timeout: TimeInterval = 10) -> Bool {
        if el.waitForExistence(timeout: timeout) {
            log("OK  見えた: " + name)
            return true
        }
        bad("見えない: " + name)
        dump(name.replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "/", with: "_"))
        return false
    }

    @discardableResult
    func tap(_ el: XCUIElement, _ name: String, timeout: TimeInterval = 10) -> Bool {
        let file = name.replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "/", with: "_")
        guard el.waitForExistence(timeout: timeout) else {
            bad("押せない(見つからない): " + name)
            dump(file)
            return false
        }
        // 上にシートなどが重なっていると押せない。少し待っても押せなければ、押さずに記録する
        var waited = 0
        while !el.isHittable && waited < 8 {
            usleep(500_000)
            waited += 1
        }
        guard el.isHittable else {
            bad("押せない(何かの下に隠れている): " + name)
            dump(file)
            return false
        }
        el.tap()
        log("OK  押した: " + name)
        return true
    }

    /// 同じ名前のボタンがいくつかあるとき、いちばん上にあって押せるものを押す
    @discardableResult
    func tapTopmost(_ labels: [String], _ name: String) -> Bool {
        for label in labels {
            let q = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label))
            let n = q.count
            var i = n - 1
            while i >= 0 {
                let el = q.element(boundBy: i)
                if el.isHittable {
                    el.tap()
                    log("OK  押した: \(name) (\(label))")
                    return true
                }
                i -= 1
            }
        }
        log("--  押せるものが無かった: " + name)
        return false
    }

    func alive(_ at: String) {
        if app.state == .runningForeground {
            log("OK  動いている: " + at)
        } else {
            bad("アプリが前面にいない(落ちた可能性): \(at) state=\(app.state.rawValue)")
        }
    }

    func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func text(containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// iOS が出す許可のダイアログ(通知・カメラ)を許可する。出なければ何もしない
    func allowSystemAlert(_ what: String) {
        let alert = springboard.alerts.firstMatch
        // 遅い日は出るまでに数秒かかる。短く待つと、次の操作のときに出てきて邪魔をする
        guard alert.waitForExistence(timeout: 12) else {
            log("--  許可のダイアログは出なかった: " + what)
            return
        }
        for label in ["許可", "Allow", "OK", "Allow While Using App", "アプリの使用中は許可"] {
            let b = alert.buttons[label]
            if b.exists {
                b.tap()
                log("OK  許可した: \(what) (\(label))")
                return
            }
        }
        let n = alert.buttons.count
        if n > 0 {
            alert.buttons.element(boundBy: n - 1).tap()
            log("OK  許可した(最後のボタン): " + what)
        }
    }

    /// 購入や復元を押すと、App Store が Apple Account のサインインを求める(本物のストアにつながっている)。
    /// ここではサインインせずにやめる
    func cancelStoreSignIn(_ what: String) {
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 25) {
            log("OK  App Store の手続きが出た(\(what)): " + alert.label)
            shot("p_signin_" + (what == "購入" ? "buy" : "restore"))
            for label in ["Cancel", "キャンセル"] {
                let b = alert.buttons[label]
                if b.exists {
                    b.tap()
                    log("OK  サインインをやめた(\(what))")
                    return
                }
            }
            bad("サインインのダイアログをやめられない(\(what))")
            dump("signin_" + what, springboard)
        } else {
            bad("\(what)を押しても、App Store の手続きが出ない")
            dump("no_signin_" + what, springboard)
            dump("no_signin_app_" + what)
        }
    }

    /// 写真の選択の画面で、いちばん新しい写真(左上)を選ぶ
    func pickNewestPhoto(_ name: String) -> Bool {
        let picker = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow.photospicker")
        for (label, root) in [("picker", picker), ("app", app)] {
            let cell = root.images.matching(identifier: "PXGGridLayout-Info").firstMatch
            if cell.waitForExistence(timeout: 12) {
                sleep(2)
                shot(name + "_picker")
                // 別のプロセスの画面なので、場所を指定して押す。開いた直後は押しても反応しないことがあるので、
                // 選択の画面が閉じるまで何度か押す
                let name0 = cell.label
                for n in 1...4 {
                    cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    sleep(3)
                    if !cell.exists {
                        log("OK  写真を選んだ: \(label) \(name0) (\(n)回目)")
                        return true
                    }
                }
                bad("写真を押しても、選択の画面が閉じない")
                dump(name + "_picker_stuck")
                return false
            }
        }
        bad("写真の選択で、写真を押せなかった")
        dump(name + "_picker_app")
        try? picker.debugDescription.data(using: .utf8)?.write(to: Self.outDir.appendingPathComponent("tree_" + name + "_picker_proc.txt"))
        return false
    }

    // MARK: 見本のデータ

    /// アプリの書類フォルダ。シミュレーターでは、テストからも同じ Mac の中のフォルダとして見える
    func appDocuments() -> URL? {
        let fm = FileManager.default
        let apps = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        guard let dirs = try? fm.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil) else { return nil }
        for d in dirs {
            let meta = d.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            if let dict = NSDictionary(contentsOf: meta), dict["MCMMetadataIdentifier"] as? String == "com.koshin.tsukiichi" {
                return d.appendingPathComponent("Documents", isDirectory: true)
            }
        }
        return nil
    }

    func ymd(_ d: Date) -> (Int, Int, Int) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    /// 3冊ぶんの見本を置く。「はると」は今日がちょうど生後11ヶ月の日になるようにする
    func seed() -> Bool {
        guard let seedDir = ProcessInfo.processInfo.environment["SEED_DIR"], !seedDir.isEmpty else {
            bad("SEED_DIR が渡されていない")
            return false
        }
        guard let docs = appDocuments() else {
            bad("アプリの書類フォルダが見つからない")
            return false
        }
        let fm = FileManager.default
        let photos = docs.appendingPathComponent("photos", isDirectory: true)
        try? fm.removeItem(at: photos)
        try? fm.createDirectory(at: photos, withIntermediateDirectories: true)

        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: Date())
        // こども: 11ヶ月前の同じ日。月末でずれる日は、合うまで1日ずつ動かす
        var kidStart = cal.date(byAdding: .month, value: -11, to: today)!
        for _ in 0..<4 where cal.date(byAdding: .month, value: 11, to: kidStart)! != today {
            kidStart = cal.date(byAdding: .day, value: 1, to: kidStart)!
        }
        let petStart = cal.date(byAdding: .day, value: 18, to: cal.date(byAdding: .month, value: -7, to: today)!)!
        let pairStart = cal.date(byAdding: .day, value: 20, to: cal.date(byAdding: .year, value: -4, to: today)!)!

        let kidMemo: [Int: String] = [2: "よく笑うようになった", 4: "首がすわった", 5: "はじめて寝返りした", 7: "おすわりできた", 9: "つかまり立ち", 10: "つたい歩き"]
        let petMemo: [Int: String] = [0: "うちに来た日", 3: "窓ぎわがお気に入り"]
        let pairMemo: [Int: String] = [0: "はじめて来た海", 3: "今年も同じ場所で"]

        func album(_ id: String, _ name: String, _ kind: String, _ iv: String, _ start: Date, _ cover: String,
                   _ prefix: String, _ count: Int, _ memo: [Int: String]) -> [String: Any] {
            var shots: [String: String] = [:]
            for k in 0..<count {
                let src = URL(fileURLWithPath: seedDir).appendingPathComponent(String(format: "%@_%02d.jpg", prefix, k))
                let dst = photos.appendingPathComponent("\(id)_\(k).jpg")
                do {
                    try fm.copyItem(at: src, to: dst)
                    shots[String(k)] = memo[k] ?? ""
                } catch {
                    bad("見本の写真を置けなかった: \(src.lastPathComponent) \(error.localizedDescription)")
                }
            }
            let (y, m, d) = ymd(start)
            return ["id": id, "name": name, "kind": kind, "iv": iv, "year": y, "month": m, "day": d,
                    "created": "2026-01-01T00:00:00Z", "shots": shots, "cover": cover]
        }
        let albums: [[String: Any]] = [
            album("demo-kid", "はると", "kid", "m1", kidStart, "ochre", "kid", 11, kidMemo),
            album("demo-pet", "むぎ", "pet", "m1", petStart, "slate", "pet", 7, petMemo),
            album("demo-pair", "ふたり", "pair", "y1", pairStart, "wine", "pair", 4, pairMemo),
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: albums, options: [.prettyPrinted])
            try data.write(to: docs.appendingPathComponent("albums.json"), options: .atomic)
        } catch {
            bad("albums.json を書けなかった: \(error.localizedDescription)")
            return false
        }
        log("OK  見本のデータを置いた: \(docs.path)")
        return true
    }

    // MARK: 1. まっさらな状態から

    func test1_FreshInstall() throws {
        log("==== 1. まっさらな状態から ====")
        app.launch()
        see(app.staticTexts["アルバムがまだありません"], "最初の画面(アルバムなし)")
        shot("f01_empty")

        tap(app.buttons["アルバムを作る"], "アルバムを作る")
        see(app.navigationBars["新しいアルバム"], "新しいアルバムのシート")
        tap(app.buttons["作成"], "作成(名前なし)")
        see(app.staticTexts["名前を入れてください。"], "名前がないときの知らせ")
        let name = app.textFields.firstMatch
        if tap(name, "名前の欄") {
            name.typeText("Haru")
        }
        shot("f02_new")
        tap(app.buttons["作成"], "作成")
        allowSystemAlert("通知")
        see(app.staticTexts["今日は誕生の日"], "できたアルバム(今日は誕生の日)")
        alive("アルバムを作ったあと")
        shot("f03_album")

        // カメラ。シミュレーターにはカメラがないので、使えない案内が出て、閉じられること
        tap(app.buttons["撮る"], "撮る")
        allowSystemAlert("カメラ")
        if see(app.staticTexts["この端末ではカメラを使えません"], "カメラが使えない案内", timeout: 15) {
            shot("f04_camera")
            tap(app.buttons["閉じる"], "カメラを閉じる")
        }
        alive("カメラを閉じたあと")

        // 写真から選ぶ → 位置合わせ → 保存
        sleep(1)
        tap(app.buttons["写真から選ぶ"], "写真から選ぶ")
        if pickNewestPhoto("f05") {
            if see(app.buttons["この位置で保存"], "位置合わせの画面", timeout: 20) {
                shot("f06_crop")
                tap(app.buttons["この位置で保存"], "この位置で保存")
                // 知らせは2.6秒で消えるので、見逃しても問題にしない。写真が枠に入ったことで確かめる
                if text(containing: "1枚を保存しました").waitForExistence(timeout: 5) {
                    log("OK  見えた: 保存の知らせ")
                } else {
                    log("--  保存の知らせは見逃した(すぐ消えるため)")
                }
            }
        }
        alive("写真を保存したあと")
        sleep(3)
        shot("f07_saved")
        let filled = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (label CONTAINS %@)", "誕生の日", "写真なし")).firstMatch
        see(filled, "誕生の日の枠に写真が入った", timeout: 5)

        // 枠を開いてメモを書く
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "誕生の日")).firstMatch
        if tap(cell, "誕生の日の枠") {
            see(app.buttons["撮り直す"], "枠のシート(写真あり)")
            let memo = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
            if tap(memo, "メモの欄") {
                if !app.keyboards.firstMatch.waitForExistence(timeout: 3) {
                    memo.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
                }
                if app.keyboards.firstMatch.waitForExistence(timeout: 4) {
                    sleep(1)
                    app.typeText("first day")
                    log("OK  メモを書いた")
                } else {
                    bad("メモの欄を押してもキーボードが出ない")
                    dump("memo_keyboard")
                }
            }
            shot("f08_slot")
            tap(app.buttons["完了"], "枠のシートを閉じる")
        }
        alive("メモを書いたあと")

        // 編集して保存、もう一度開いて削除
        sleep(1)
        if tap(app.buttons["編集"], "編集") {
            see(app.navigationBars["アルバムを編集"], "編集のシート")
            tap(app.buttons["紺"], "表紙の色を紺に", timeout: 3)
            shot("f09_edit")
            tap(app.buttons["保存"], "編集を保存")
        }
        sleep(1)
        shot("f10_edited")
        if tap(app.buttons["編集"], "編集(削除のため)") {
            tap(button(containing: "このアルバムを削除"), "このアルバムを削除")
            tap(app.buttons["削除する"], "削除する")
            see(app.staticTexts["アルバムがまだありません"], "削除のあと、最初の画面に戻る", timeout: 10)
        }
        alive("アルバムを消したあと")
        shot("f11_deleted")
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
    }

    // MARK: 2. 見本のデータで、ストア用の画面と Pro

    func test2_SeededAndPro() throws {
        log("==== 2. 見本のデータと Pro ====")
        app.launch()   // 書類フォルダを作らせる
        sleep(2)
        app.terminate()
        guard seed() else {
            XCTFail(problems.joined(separator: "\n"))
            return
        }

        app.launch()
        see(app.staticTexts["はると"], "一覧に見本のアルバム")
        see(app.staticTexts["むぎ"], "一覧に2冊目", timeout: 4)
        see(app.staticTexts["ふたり"], "一覧に3冊目", timeout: 4)
        sleep(2)
        shot("s01_home")

        // アルバムの中
        tap(button(containing: "はると"), "「はると」を開く")
        see(app.staticTexts["今日は生後11ヶ月の日"], "今日は生後11ヶ月の日")
        sleep(1)
        shot("s02_album")

        // タイムラプス
        if tap(app.buttons["タイムラプス"], "タイムラプス") {
            see(app.buttons["止める"], "タイムラプスの画面")
            sleep(4)
            tap(app.buttons["止める"], "止める")
            sleep(1)
            shot("s03_player")
            tap(app.buttons["はやい"], "速さ: はやい", timeout: 3)
            if tap(app.buttons["動画で保存"], "動画で保存") {
                let making = app.staticTexts["動画を作っています"]
                _ = making.waitForExistence(timeout: 5)
                let gone = NSPredicate(format: "exists == false")
                let done = expectation(for: gone, evaluatedWith: making)
                if XCTWaiter().wait(for: [done], timeout: 120) == .completed {
                    sleep(3)
                    if text(containing: "動画を作れませんでした").exists {
                        bad("動画を作れなかった(知らせが出た)")
                    } else {
                        log("OK  動画ができて、共有シートが開いた(はず)")
                    }
                    shot("s04_share")
                    try? app.debugDescription.data(using: .utf8)?.write(to: Self.outDir.appendingPathComponent("tree_share.txt"))
                    // 共有シートを閉じる(右上の×)。名前で押せなければ場所で押す
                    if !tapTopmost(["Close", "閉じる", "close", "xmark"], "共有シートを閉じる") {
                        app.coordinate(withNormalizedOffset: CGVector(dx: 0.905, dy: 0.118)).tap()
                    }
                    sleep(2)
                    if !app.buttons["動画で保存"].isHittable {
                        app.coordinate(withNormalizedOffset: CGVector(dx: 0.905, dy: 0.118)).tap()
                        sleep(2)
                    }
                } else {
                    bad("動画づくりが120秒で終わらない")
                }
            }
            alive("動画を作ったあと")
            shot("s04b_after_share")
            tapTopmost(["閉じる"], "タイムラプスを閉じる")
        }

        // 見くらべ
        sleep(1)
        if tap(app.buttons["見くらべ"], "見くらべ") {
            see(app.staticTexts["まんなかの線を左右に動かします"], "見くらべの画面")
            sleep(1)
            shot("s05_compare")
            tapTopmost(["閉じる"], "見くらべを閉じる")
        }
        alive("見くらべを閉じたあと")

        // 枠のシート(メモつき)
        sleep(1)
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "生後5ヶ月")).firstMatch
        if tap(cell, "生後5ヶ月の枠") {
            see(app.buttons["撮り直す"], "枠のシート")
            sleep(1)
            shot("s06_slot")
            tap(app.buttons["完了"], "枠のシートを閉じる")
        }

        // 今日の1枚を、前回の写真を重ねて位置合わせ
        sleep(1)
        tap(app.buttons["写真から選ぶ"], "写真から選ぶ(今日の分)")
        if pickNewestPhoto("s07") {
            if see(app.buttons["この位置で保存"], "位置合わせの画面(前回を重ねる)", timeout: 20) {
                see(app.staticTexts["前回を重ねる"], "前回を重ねるスライダー", timeout: 3)
                sleep(1)
                shot("s07_crop")
                tap(app.buttons["この位置で保存"], "この位置で保存")
                see(text(containing: "1枚を保存しました"), "保存の知らせ", timeout: 8)
            }
        }
        sleep(3)
        shot("s08_saved")
        alive("今日の1枚を保存したあと")

        // 一覧に戻って設定 → Pro
        tap(app.navigationBars.buttons.firstMatch, "一覧に戻る")
        sleep(1)
        shot("s09_home_after")
        tap(app.buttons["設定"], "設定")
        see(app.navigationBars["設定"], "設定のシート")
        see(text(containing: "無料プラン"), "無料プランの表示", timeout: 5)
        shot("s10_settings")
        tap(button(containing: "Pro(買い切り)"), "Pro(買い切り)")
        see(app.staticTexts["買い切りで、ずっと使える"], "Proのシート")
        see(app.buttons["以前の購入を復元する"], "復元のボタン")
        let buy = button(containing: "購入する")
        if see(buy, "購入のボタン") {
            // 値段は App Store から読む。読めるまで少し待つ
            let hasPrice = button(containing: "で購入する").waitForExistence(timeout: 15)
            if hasPrice {
                log("OK  購入のボタンに、ストアから読んだ値段が出た: " + buy.label)
            } else {
                bad("購入のボタンに値段が出ない: " + buy.label)
            }
            sleep(1)
            shot("p01_pro")
            buy.tap()
            log("OK  押した: 購入のボタン")
            cancelStoreSignIn("購入")
            alive("購入をやめたあと")
            sleep(2)
            shot("p02_after_buy_cancel")
        }
        tap(app.buttons["閉じる"], "Proのシートを閉じる")
        tap(app.buttons["完了"], "設定を閉じる")

        // 無料で2つ目を作ろうとすると Pro の案内。そこから復元を押す
        sleep(1)
        tap(app.buttons["新しいアルバム"], "新しいアルバム(無料、もう3冊ある)")
        if see(app.staticTexts["2つ目のアルバムはProで作れます"], "無料は2つ目でProの案内", timeout: 8) {
            sleep(1)
            shot("p03_limit")
            tap(app.buttons["以前の購入を復元する"], "以前の購入を復元する")
            cancelStoreSignIn("復元")
            alive("復元をやめたあと")
            sleep(2)
            shot("p04_after_restore_cancel")
            tap(app.buttons["閉じる"], "Proのシートを閉じる")
        }

        // タイムラプスの画面からも Pro の案内に行ける
        sleep(1)
        tap(button(containing: "むぎ"), "「むぎ」を開く")
        if tap(app.buttons["タイムラプス"], "タイムラプス(むぎ)") {
            sleep(2)
            shot("s11_player_pet")
            if tap(app.buttons["Proを見る"], "Proを見る") {
                see(app.staticTexts["ロゴなしの動画はProで保存できます"], "タイムラプスからのProの案内")
                sleep(1)
                shot("p05_pro_from_player")
                // 下のタイムラプスにも「閉じる」があるので、上にあるほうを押す
                tapTopmost(["閉じる"], "Proのシートを閉じる")
            }
            sleep(1)
            tapTopmost(["閉じる"], "タイムラプスを閉じる")
        }
        sleep(1)
        shot("s12_album_pet")
        tap(app.navigationBars.buttons.firstMatch, "一覧に戻る")
        tap(button(containing: "ふたり"), "「ふたり」を開く")
        sleep(1)
        shot("s13_album_pair")
        alive("最後")
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
    }
}
