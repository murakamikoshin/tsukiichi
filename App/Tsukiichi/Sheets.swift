import SwiftUI
import UIKit

/// 選択肢を横に並べる丸いボタンの列。入りきらなければ折り返す
struct Chips<T: Hashable & Identifiable>: View {
    let items: [T]
    let name: (T) -> String
    @Binding var selection: T

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items) { item in
                let on = item == selection
                Button { selection = item } label: {
                    Text(name(item)).style(.buttonSm).foregroundStyle(on ? Theme.bg : Theme.ink)
                        .padding(.vertical, 8).padding(.horizontal, 16)
                        .background(on ? Theme.ink : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 1))
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 左から詰めて、はみ出したら次の行へ送る並べ方
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = place(subviews, width: bounds.width)
        for (i, p) in rows.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowH = max(rowH, size.height)
            maxW = max(maxW, x - spacing)
        }
        return (points, maxW, y + rowH)
    }
}

/// 入力欄の見出しつきの枠
struct Field<Content: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).style(.body4).foregroundStyle(Theme.mute)
            content
            if let hint { Text(hint).style(.caption5).foregroundStyle(Theme.mute) }
        }
    }
}

struct NewAlbumSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let onCreate: (Album) -> Void

    @State private var name = ""
    @State private var kind: Kind = .kid
    @State private var iv: Interval = .m1
    @State private var start = Cal.today()
    @State private var error = ""
    @FocusState private var nameFocus: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("新しいアルバム").style(.heading6).foregroundStyle(Theme.ink)
                Field(label: "名前") {
                    TextField("はると、むぎ、ふたりの記念日 など", text: $name)
                        .style(.body3)
                        .focused($nameFocus)
                        .submitLabel(.done)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1))
                }
                Field(label: "だれの記録") {
                    Chips(items: Kind.allCases, name: { $0.name }, selection: $kind)
                }
                Field(label: "はじまりの日", hint: "誕生日、おむかえした日、付き合った日など") {
                    DatePicker("はじまりの日", selection: $start, in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                }
                Field(label: "撮る間隔") {
                    Chips(items: Interval.allCases, name: { $0.name }, selection: $iv)
                }
                if !error.isEmpty { Text(error).style(.body4).foregroundStyle(Theme.bad) }
                HStack(spacing: 8) {
                    Button("やめる") { dismiss() }.buttonStyle(AppButton())
                    Button("アルバムを作る") { create() }.buttonStyle(AppButton(kind: .primary))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .background(Theme.raise.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationCornerRadius(24)
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty {
            error = "名前を入れてください。"
            nameFocus = true
            return
        }
        let first = store.albums.isEmpty
        let al = store.addAlbum(name: String(n.prefix(30)), kind: kind, iv: iv, start: start)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Tag(text: "Pro", kind: .pro)
                    Text(shop.isPro ? "Proを使っています" : (reason ?? "買い切りで、ずっと使える"))
                        .style(.heading5).foregroundStyle(Theme.ink)
                }
                VStack(spacing: 0) {
                    row("books.vertical", "アルバムをいくつでも", "無料は\(Store.freeAlbums)つまで")
                    Rectangle().fill(Theme.line).frame(height: 1)
                    row("film", "ロゴなしのタイムラプス動画", "無料は左下にアプリ名が入ります")
                    Rectangle().fill(Theme.line).frame(height: 1)
                    row("checkmark.seal", "支払いは1回だけ", "月額はありません")
                }
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1))
                if !shop.isPro {
                    Button {
                        Task { await shop.buy() }
                    } label: {
                        Text(shop.product.map { "\($0.displayPrice)で購入する" } ?? "購入する")
                    }
                    .buttonStyle(AppButton(kind: .primary))
                    .disabled(shop.busy)
                    Button("以前の購入を復元する") { Task { await shop.restore() } }
                        .buttonStyle(AppButton())
                        .disabled(shop.busy)
                }
                Button("閉じる") { dismiss() }.buttonStyle(AppButton(kind: .quiet))
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .background(Theme.raise.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationCornerRadius(24)
        .toast($shop.message)
    }

    private func row(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(Theme.ink).frame(width: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).style(.title3).foregroundStyle(Theme.ink)
                Text(sub).style(.body6).foregroundStyle(Theme.mute)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("設定").style(.heading6).foregroundStyle(Theme.ink)
                VStack(spacing: 0) {
                    Button { showPro = true } label: {
                        line("crown", "Pro(買い切り)", shop.isPro ? "購入済み" : "無料プラン", chevron: true)
                    }
                    divider
                    Button { openURL(Self.supportURL) } label: { line("questionmark.circle", "使い方とお問い合わせ", nil, chevron: true) }
                    divider
                    Button { openURL(Self.privacyURL) } label: { line("hand.raised", "プライバシーポリシー", nil, chevron: true) }
                }
                .buttonStyle(PressScale())
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1))

                Field(label: "通知の時刻", hint: "記念日の朝、この時刻にお知らせします。") {
                    Chips(items: [7, 8, 9, 12, 18, 20].map(Hour.init), name: { "\($0.value)時" },
                          selection: Binding(get: { Hour(value: store.notifyHour) }, set: { store.notifyHour = $0.value }))
                }
                if denied {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("通知が許可されていません。設定アプリで許可すると、記念日にお知らせが届きます。")
                            .style(.body6).foregroundStyle(Theme.ink)
                        Button("設定を開く") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(AppButton(small: true, wide: false))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surf, in: RoundedRectangle(cornerRadius: 16))
                }
                Text("バージョン \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .dot(12).foregroundStyle(Theme.mute)
                Button("閉じる") { dismiss() }.buttonStyle(AppButton(kind: .quiet))
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .background(Theme.raise.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationCornerRadius(24)
        .sheet(isPresented: $showPro) { ProSheet() }
        .task { denied = await Notifier.isDenied() }
    }

    private var divider: some View { Rectangle().fill(Theme.line).frame(height: 1) }

    private func line(_ icon: String, _ title: String, _ sub: String?, chevron: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(Theme.ink).frame(width: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).style(.title3).foregroundStyle(Theme.ink)
                if let sub { Text(sub).style(.body6).foregroundStyle(Theme.mute) }
            }
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.mute) }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

struct Hour: Hashable, Identifiable {
    let value: Int
    var id: Int { value }
}
