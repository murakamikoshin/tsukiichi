import StoreKit
import StoreKitTest
import XCTest
@testable import Tsukiichi

/// 課金の流れを、手元の設定(Tsukiichi.storekit)で確かめる。本物のストアにはつながない。
/// 見ること: 商品が読める、買うと Pro になる、開き直しても Pro、復元、返金で無料に戻る、記録が無いときの復元。
@MainActor
final class PurchaseTests: XCTestCase {
    private func note(_ s: String) {
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSHomeDirectory()
        let dir = URL(fileURLWithPath: home).appendingPathComponent("tsukiichi-shots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("purchase_log.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + s + "\n").write(to: url, atomically: true, encoding: .utf8)
        print("PURCHASE " + s)
    }

    func testBuyReopenRestoreRefund() async throws {
        // 手元のストアなら数秒で終わる。本物のストアにつながってサインイン待ちになったら、早めに打ち切る
        executionTimeAllowance = 60
        let session = try SKTestSession(configurationFileNamed: "Tsukiichi")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        let shop = Purchases()
        await shop.refresh()
        XCTAssertFalse(shop.isPro, "最初は無料")
        note("最初は無料: \(!shop.isPro)")

        await shop.loadProduct()
        let product = try XCTUnwrap(shop.product, "商品を読めない")
        XCTAssertEqual(product.id, Purchases.productID)
        XCTAssertEqual(product.type, .nonConsumable)
        note("商品を読めた: \(product.id) \(product.displayName) \(product.displayPrice)")

        await shop.buy()
        XCTAssertTrue(shop.isPro, "買ったら Pro")
        XCTAssertEqual(shop.message, "Proになりました")
        note("買ったあと Pro: \(shop.isPro) / 知らせ: \(shop.message ?? "(なし)")")

        // アプリを開き直したのと同じ(新しい入れ物)でも Pro のまま
        let reopened = Purchases()
        await reopened.refresh()
        XCTAssertTrue(reopened.isPro, "開き直しても Pro")
        note("開き直しても Pro: \(reopened.isPro)")

        await reopened.restore()
        XCTAssertTrue(reopened.isPro)
        XCTAssertEqual(reopened.message, "購入を復元しました")
        note("復元: \(reopened.message ?? "(なし)")")

        // 返金されたら Pro でなくなる
        if let t = session.allTransactions().first {
            try session.refundTransaction(identifier: t.identifier)
            try await Task.sleep(nanoseconds: 1_500_000_000)
            await reopened.refresh()
            XCTAssertFalse(reopened.isPro, "返金されたら無料に戻る")
            note("返金のあと Pro: \(reopened.isPro)")
        } else {
            XCTFail("購入の記録が無い")
        }

        // 購入の記録が無いときの復元
        session.clearTransactions()
        let fresh = Purchases()
        await fresh.refresh()
        XCTAssertFalse(fresh.isPro)
        await fresh.restore()
        XCTAssertFalse(fresh.isPro)
        XCTAssertEqual(fresh.message, "復元できる購入が見つかりませんでした。")
        note("記録が無いときの復元: \(fresh.message ?? "(なし)")")
    }
}
