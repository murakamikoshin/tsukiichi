import SwiftUI

/// 撮る・選ぶの行き先。アルバムと枠を持って回す
struct ShotTarget: Identifiable, Hashable {
    let albumID: String
    let k: Int
    var id: String { "\(albumID)_\(k)" }
}

/// 一覧。表紙が並ぶ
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
                LazyVStack(spacing: 16) {
                    ForEach(sorted) { al in
                        CoverTile(album: al, today: today, capture: capture)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                if !store.albums.isEmpty {
                    Text("写真はこのiPhoneの中だけに保存されます。どこにも送信されません。")
                        .font(.caption)
                        .foregroundStyle(Theme.mute)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 24)
                        .padding(.bottom, 32)
                }
            }
            .overlay {
                if store.albums.isEmpty {
                    ContentUnavailableView {
                        Label("アルバムがまだありません", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("誕生日や記念日を登録すると、その日ごとに1枚ずつ撮りためていけます。")
                    } actions: {
                        Button("アルバムを作る") { add() }
                            .buttonStyle(AppButton(kind: .fill, wide: false))
                    }
                }
            }
            .background(Theme.bg)
            .navigationTitle("つきいちアルバム")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("設定")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { add() } label: { Image(systemName: "plus") }
                        .accessibilityLabel("新しいアルバム")
                }
            }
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

    /// 今日が撮る日のアルバムを上に
    private var sorted: [Album] {
        let due = store.albums.filter { $0.dueSlot(today: today) != nil }
        let rest = store.albums.filter { $0.dueSlot(today: today) == nil }
        return due + rest
    }

    private func add() {
        if !shop.isPro && store.albums.count >= Store.freeAlbums { showPro = true } else { showNew = true }
    }
}

/// 一覧の1冊。表紙の色の面に、名前と、いちばん新しい1枚
struct CoverTile: View {
    @EnvironmentObject private var store: Store
    let album: Album
    let today: Date
    @ObservedObject var capture: CaptureFlow

    var body: some View {
        let cover = Palette.cover(album.coverID)
        let due = album.dueSlot(today: today)
        let next = album.nextSlot(today: today)
        let missed = album.pastSlots(today: today).filter { !$0.isToday && album.shots[$0.k] == nil }.count
        let status = due.map { album.dueText($0.k) }
            ?? "あと\(Cal.days(from: today, to: next.date))日で\(album.slotLabel(next.k))"

        VStack(spacing: 16) {
            NavigationLink(value: album.id) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.name).font(.title3.bold()).multilineTextAlignment(.leading)
                        Text("\(album.iv.name)、\(album.shots.count)枚").font(.subheadline).opacity(0.82)
                        if missed > 0 {
                            Text("撮りそびれ \(missed)枚").font(.subheadline).opacity(0.82)
                        }
                        Spacer(minLength: 16)
                        Text(status).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    thumb
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFade())
            if let due {
                DueButtons(cover: cover.color) {
                    capture.camera = ShotTarget(albumID: album.id, k: due.k)
                } onPick: {
                    capture.picker = ShotTarget(albumID: album.id, k: due.k)
                }
            }
        }
        .padding(16)
        .foregroundStyle(.white)
        .background(cover.color, in: RoundedRectangle(cornerRadius: 5))
        .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
        // 写真が差し替わったら描き直す。id はアルバムごとに別にする(同じ id が並ぶと、2冊目からが表示されない)
        .id("\(album.id)-\(store.photoRev)")
    }

    /// 白いふちのついたプリント
    @ViewBuilder private var thumb: some View {
        if let k = album.shotKeys.last, let img = store.image(album.id, k) {
            PrintView(image: img, date: album.slotDate(k), radius: 0)
                .padding(4)
                .background(.white, in: RoundedRectangle(cornerRadius: 2))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .frame(width: 112, height: 112)
        } else {
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 2))
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
        }
    }
}
