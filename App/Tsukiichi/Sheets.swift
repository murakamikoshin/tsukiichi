import SwiftUI
import UIKit

/// 新しいアルバム。標準のフォーム
struct NewAlbumSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let onCreate: (Album) -> Void

    @State private var name = ""
    @State private var kind: Kind = .kid
    @State private var iv: Interval = .m1
    @State private var start = Cal.today()
    @State private var cover = Kind.kid.defaultCover
    @State private var error = ""
    @FocusState private var nameFocus: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名前(はると、むぎ など)", text: $name)
                        .focused($nameFocus)
                        .submitLabel(.done)
                    DatePicker("はじまりの日", selection: $start, in: ...Date(), displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                    Picker("撮る間隔", selection: $iv) {
                        ForEach(Interval.allCases) { Text($0.name).tag($0) }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("はじまりの日は、誕生日、おむかえした日、付き合った日など。")
                        if !error.isEmpty { Text(error).foregroundStyle(Theme.bad) }
                    }
                }
                Section("だれの記録") {
                    Picker("だれの記録", selection: $kind) {
                        ForEach(Kind.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Section("表紙の色") {
                    CoverSwatches(selection: $cover)
                }
            }
            .navigationTitle("新しいアルバム")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("作成") { create() }
                }
            }
        }
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty {
            error = "名前を入れてください。"
            nameFocus = true
            return
        }
        let first = store.albums.isEmpty
        let al = store.addAlbum(name: String(n.prefix(30)), kind: kind, iv: iv, start: start, cover: cover)
        dismiss()
        onCreate(al)
        // 最初のアルバムを作ったときに、通知の許可をたずねる
        if first {
            Task {
                if await Notifier.requestPermission() { store.rescheduleNotifications() }
            }
        }
    }
}

/// 買い切り Pro の案内
struct ProSheet: View {
    @EnvironmentObject private var shop: Purchases
    @Environment(\.dismiss) private var dismiss

    var reason: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(shop.isPro ? "Proを使っています" : (reason ?? "買い切りで、ずっと使える"))
                        .font(.title2.bold())
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 4))
                }
                Section {
                    benefit("アルバムをいくつでも", "無料は\(Store.freeAlbums)つまで")
                    benefit("ロゴなしのタイムラプス動画", "無料は左下にアプリ名が入ります")
                    benefit("支払いは1回だけ", "月額はありません")
                }
                if !shop.isPro {
                    Section {
                        Button {
                            Task { await shop.buy() }
                        } label: {
                            Text(shop.product.map { "\($0.displayPrice)で購入する" } ?? "購入する")
                        }
                        .buttonStyle(AppButton(kind: .fill))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    Section {
                        Button("以前の購入を復元する") { Task { await shop.restore() } }
                    }
                    .disabled(shop.busy)
                }
            }
            .navigationTitle("Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .toast($shop.message)
    }

    private func benefit(_ title: String, _ sub: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(sub).font(.subheadline).foregroundStyle(Theme.mute)
            }
        } icon: {
            Image(systemName: "checkmark").foregroundStyle(Theme.mute)
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var shop: Purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showPro = false
    @State private var denied = false

    static let supportURL = URL(string: "https://koshinstudio.com/tsukiichi/contact/")!
    static let privacyURL = URL(string: "https://koshinstudio.com/tsukiichi/privacy/")!
    private static let hours = [7, 8, 9, 12, 18, 20]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showPro = true } label: {
                        LabeledContent("Pro(買い切り)", value: shop.isPro ? "購入済み" : "無料プラン")
                    }
                }
                Section {
                    Picker("通知の時刻", selection: Binding(get: { store.notifyHour }, set: { store.notifyHour = $0 })) {
                        ForEach(Self.hours, id: \.self) { Text("\($0)時").tag($0) }
                    }
                } footer: {
                    Text("記念日の朝、この時刻にお知らせします。")
                }
                if denied {
                    Section {
                        Text("通知が許可されていません。設定アプリで許可すると、記念日にお知らせが届きます。")
                        Button("設定を開く") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
                Section {
                    Link("使い方とお問い合わせ", destination: Self.supportURL)
                    Link("プライバシーポリシー", destination: Self.privacyURL)
                }
                Section {
                    LabeledContent("バージョン", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showPro) { ProSheet() }
        .task { denied = await Notifier.isDenied() }
    }
}
