import StoreKit
import SwiftUI

/// 買い切りの Pro。サブスクはない。
/// App Store Connect に、非消耗型のアプリ内課金を productID の ID で1つ登録する。値段はそこで決める(アプリは表示するだけ)。
@MainActor
final class Purchases: ObservableObject {
    static let productID = "com.koshin.tsukiichi.pro"

    @Published private(set) var isPro = false
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    /// 画面に出す知らせ(成功・失敗)
    @Published var message: String?

    private var updates: Task<Void, Never>?

    init() {
        // テスト(Tests/PurchaseTests.swift)の中では、テストが用意する手元のストアを使う。
        // その前に本物のストアを読みにいかないよう、ここでは何もしない
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let t) = result {
                    await t.finish()
                    await self?.refresh()
                }
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    deinit { updates?.cancel() }

    func loadProduct() async {
        product = try? await Product.products(for: [Self.productID]).first
    }

    func refresh() async {
        var pro = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil {
                pro = true
            }
        }
        isPro = pro
    }

    func buy() async {
        if product == nil { await loadProduct() }
        guard let product else {
            message = "ストアにつながりませんでした。通信を確認して、もう一度試してください。"
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                if case .verified(let t) = result {
                    await t.finish()
                    await refresh()
                    message = "Proになりました"
                } else {
                    message = "購入を確認できませんでした。"
                }
            case .pending:
                message = "承認待ちです。承認されるとProになります。"
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch StoreKitError.userCancelled {
            // 自分でやめたときは、何も出さない
        } catch {
            message = "購入できませんでした。もう一度試してください。"
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = isPro ? "購入を復元しました" : "復元できる購入が見つかりませんでした。"
        } catch StoreKitError.userCancelled {
            // サインインを自分でやめたときは、何も出さない
        } catch {
            message = "復元できませんでした。もう一度試してください。"
        }
    }
}
