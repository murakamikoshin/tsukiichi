import SwiftUI

/// 撮る・選ぶの行き先。アルバムと枠を持って回す
struct ShotTarget: Identifiable, Hashable {
    let albumID: String
    let k: Int
    var id: String { "\(albumID)_\(k)" }
}

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var shop: Purchases
    @Environment(\.scenePhase) private var phase

    @State private var path: [String] = []
    @State private var showNew = false
    @State private var showPro = false
    @State private var showSettings = false
    @State private var today = Cal.today()
    @State private var toast: String?
    @StateObject private var capture = CaptureFlow()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    ForEach(dueList) { item in
                        TodayCard(title: "今日は\(item.album.name)の\(item.album.slotLabel(item.slot.k))", today: today) {
                            capture.camera = ShotTarget(albumID: item.album.id, k: item.slot.k)
                        } onPick: {
                            capture.picker = ShotTarget(albumID: item.album.id, k: item.slot.k)
                        }
                    }
                    if store.albums.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 12) {
                            ForEach(store.albums) { al in
                                NavigationLink(value: al.id) { AlbumCard(album: al, today: today) }
                                    .buttonStyle(PressScale())
                            }
                        }
                    }
                    Button {
                        if !shop.isPro && store.albums.count >= Store.freeAlbums { showPro = true } else { showNew = true }
                    } label: { Label("新しいアルバムを作る", systemImage: "plus") }
                        .buttonStyle(AppButton(kind: .dark))
                    Text("写真はこのiPhoneの中だけに保存されます。どこにも送信されません。")
                        .style(.caption5).foregroundStyle(Theme.mute)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 48)
            }
            .background(Theme.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                AlbumView(albumID: id, capture: capture)
            }
        }
        .sheet(isPresented: $showNew) {
            NewAlbumSheet { al in
                path = [al.id]
                toast = "「\(al.name)」を作りました"
            }
        }
        .sheet(isPresented: $showPro) { ProSheet(reason: "2つ目のアルバムはProで作れます") }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .modifier(CaptureSheets(flow: capture, toast: $toast))
        .toast($toast)
        .onChange(of: phase) { _, new in if new == .active { today = Cal.today() } }
        .onChange(of: store.openAlbumID) { _, id in
            if let id, store.album(id) != nil { path = [id] }
            store.openAlbumID = nil
        }
    }

    private var dueList: [DueItem] {
        store.albums.compactMap { al in al.dueSlot(today: today).map { DueItem(album: al, slot: $0) } }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("つきいちアルバム").style(.heading6).foregroundStyle(Theme.ink)
            Spacer()
            if shop.isPro { Tag(text: "Pro", kind: .pro) }
            Button { showSettings = true } label: { Label("設定", systemImage: "gearshape") }
                .buttonStyle(AppButton(small: true, wide: false))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 40, weight: .light)).foregroundStyle(Theme.mute)
            Text("アルバムがまだありません").style(.title3).foregroundStyle(Theme.ink)
            Text("誕生日や記念日を登録すると、その日ごとに1枚ずつ撮りためていけます。")
                .style(.body6).foregroundStyle(Theme.mute).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Theme.surf, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct DueItem: Identifiable {
    let album: Album
    let slot: Slot
    var id: String { album.id }
}

/// 押すと少し縮むだけのボタン(カード用)
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.easeFast, value: configuration.isPressed)
    }
}

/// 「今日撮る」の黒いカード
struct TodayCard: View {
    let title: String
    let today: Date
    let onShoot: () -> Void
    let onPick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Cal.stamp(today)).dot(14).foregroundStyle(Theme.stamp)
            Text(title).style(.heading5).foregroundStyle(Theme.bg)
            HStack(spacing: 8) {
                Button(action: onShoot) { Label("カメラで撮る", systemImage: "camera") }
                    .buttonStyle(AppButton(kind: .primary))
                Button(action: onPick) { Label("写真から選ぶ", systemImage: "photo") }
                    .buttonStyle(AppButton())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// 一覧の1行
struct AlbumCard: View {
    @EnvironmentObject private var store: Store
    let album: Album
    let today: Date

    var body: some View {
        let due = album.dueSlot(today: today)
        let next = album.nextSlot(today: today)
        let missed = album.pastSlots(today: today).filter { !$0.isToday && album.shots[$0.k] == nil }.count
        HStack(spacing: 16) {
            Group {
                if let k = album.shotKeys.last, let img = store.image(album.id, k) {
                    PrintView(image: img, date: album.slotDate(k), radius: 8)
                } else {
                    EmptyPrint(text: "まだ0枚", radius: 8)
                }
            }
            .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 4) {
                Text(album.name).style(.title2).foregroundStyle(Theme.ink).lineLimit(2)
                Text(due != nil ? "今日が\(album.slotLabel(due!.k))" : "次は\(album.slotLabel(next.k))、あと\(Cal.days(from: today, to: next.date))日")
                    .style(.body6).foregroundStyle(Theme.mute)
                HStack(spacing: 4) {
                    Tag(text: album.iv.name)
                    Tag(text: "\(album.shots.count)枚")
                    if due != nil { Tag(text: "今日撮る", kind: .hot) }
                    if missed > 0 { Tag(text: "撮りそびれ \(missed)") }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(Theme.surf, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(due != nil ? Theme.acc : Color.clear, lineWidth: 1))
        .id(store.photoRev)
    }
}
