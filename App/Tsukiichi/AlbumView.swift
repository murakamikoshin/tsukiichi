import SwiftUI

/// アルバムの中。上は表紙の色の帯、その下に写真が端から端まで並ぶ
struct AlbumView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    let albumID: String
    @ObservedObject var capture: CaptureFlow

    @State private var today = Cal.today()
    @State private var slot: Slot?
    @State private var showEdit = false
    @State private var showPlayer = false
    @State private var showCompare = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        Group {
            if let al = store.album(albumID) {
                content(al)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase) { _, new in if new == .active { today = Cal.today() } }
    }

    private func content(_ al: Album) -> some View {
        let cover = Palette.cover(al.coverID)
        let past = al.pastSlots(today: today)
        let next = al.nextSlot(today: today)
        let due = al.dueSlot(today: today)
        let count = al.shots.count
        return ScrollView {
            VStack(spacing: 0) {
                band(al, cover: cover, due: due, next: next)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Button { showPlayer = true } label: { Label("タイムラプス", systemImage: "play") }
                        Button { showCompare = true } label: { Label("見くらべ", systemImage: "rectangle.split.2x1") }
                    }
                    .buttonStyle(AppButton())
                    .disabled(count < 2)
                    .padding(16)
                    if count < 2 {
                        Text("2枚たまると、タイムラプスと見くらべが使えます。")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                    }
                    LazyVGrid(columns: columns, spacing: 2) {
                        waiting(al, next: next, wash: cover.wash)
                        ForEach(past.reversed()) { s in
                            Button { slot = s } label: { cell(al, s, wash: cover.wash) }
                                .buttonStyle(PressFade())
                        }
                    }
                    .id(store.photoRev)
                }
                .frame(maxWidth: .infinity, minHeight: 600, alignment: .top)
                .padding(.bottom, 48)
                .background(Theme.bg)
            }
        }
        // 上に引っぱったときと、バーの下に、表紙の色が見えるようにする
        .background {
            VStack(spacing: 0) {
                cover.color
                Theme.bg
            }
            .ignoresSafeArea()
        }
        .coverBar(cover.color)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("編集") { showEdit = true }
            }
        }
        .sheet(item: $slot) { s in
            SlotSheet(albumID: al.id, slot: s, capture: capture)
        }
        .sheet(isPresented: $showEdit) { EditAlbumSheet(albumID: al.id) }
        .fullScreenCover(isPresented: $showPlayer) { PlayerView(album: al) }
        .fullScreenCover(isPresented: $showCompare) { CompareView(album: al) }
    }

    private func band(_ al: Album, cover: Palette.Cover, due: Slot?, next: Slot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(al.name).font(.largeTitle.bold())
            Text("\(al.kind.name)、\(al.iv.name)、\(Cal.slash(al.startDate))から")
                .font(.subheadline)
                .opacity(0.82)
            if let due {
                Text("今日は\(al.slotLabel(due.k))の日")
                    .font(.headline)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                DueButtons(cover: cover.color) {
                    capture.camera = ShotTarget(albumID: al.id, k: due.k)
                } onPick: {
                    capture.picker = ShotTarget(albumID: al.id, k: due.k)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("あと\(Cal.days(from: today, to: next.date))日で\(al.slotLabel(next.k))").font(.headline)
                    Text(Cal.slash(next.date)).font(.subheadline).opacity(0.82)
                }
                .padding(.top, 20)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 24)
        .background(cover.color)
    }

    /// 次に来る枠(まだ撮れない)
    private func waiting(_ al: Album, next: Slot, wash: Color) -> some View {
        wash
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Text("あと\(Cal.days(from: today, to: next.date))日").font(.subheadline).foregroundStyle(Theme.mute)
            }
            .overlay(alignment: .topLeading) { label(al.slotLabel(next.k), onPhoto: false) }
            .accessibilityElement(children: .combine)
    }

    private func cell(_ al: Album, _ s: Slot, wash: Color) -> some View {
        let name = al.slotLabel(s.k)
        let has = al.shots[s.k] != nil
        return Group {
            if has, let img = store.image(al.id, s.k) {
                PrintView(image: img, date: s.date, radius: 0)
                    .modifier(Develop(active: store.freshKey == "\(al.id)_\(s.k)"))
                    .overlay(alignment: .topLeading) { label(name, onPhoto: true) }
            } else {
                wash
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if s.isToday {
                            Text("今日").font(.subheadline.bold()).foregroundStyle(Theme.todayText)
                        } else {
                            Image(systemName: "plus").foregroundStyle(Theme.mute)
                        }
                    }
                    .overlay {
                        if s.isToday { Rectangle().strokeBorder(Theme.today, lineWidth: 2) }
                    }
                    .overlay(alignment: .topLeading) { label(name, onPhoto: false) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)、\(Cal.slash(s.date))\(has ? "" : "、写真なし")")
    }

    private func label(_ text: String, onPhoto: Bool) -> some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(onPhoto ? Color.white : Theme.ink)
            .shadow(color: .black.opacity(onPhoto ? 0.75 : 0), radius: 1.5, y: 1)
            .padding(.leading, 7)
            .padding(.top, 6)
    }
}

/// 枠を押したときのシート。写真、メモ、撮り直し、削除
struct SlotSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let albumID: String
    let slot: Slot
    @ObservedObject var capture: CaptureFlow

    @State private var memo = ""
    @State private var confirmDelete = false

    var body: some View {
        let al = store.album(albumID)
        let has = al?.shots[slot.k] != nil
        NavigationStack {
            Form {
                if has, let img = store.image(albumID, slot.k) {
                    Section {
                        PrintView(image: img, date: slot.date, radius: 0)
                            .listRowInsets(EdgeInsets())
                    } footer: {
                        Text(Cal.slash(slot.date))
                    }
                    Section {
                        TextField("ひとことメモ(はじめて寝返りした、など)", text: $memo, axis: .vertical)
                            .lineLimit(2...3)
                            .onChange(of: memo) { _, new in if new.count > 60 { memo = String(new.prefix(60)) } }
                    }
                } else {
                    Section {
                        Text("\(Cal.slash(slot.date))の写真はまだありません。").foregroundStyle(Theme.mute)
                    }
                }
                Section {
                    Button { open(camera: true) } label: { Label(has ? "撮り直す" : "カメラで撮る", systemImage: "camera") }
                    Button { open(camera: false) } label: { Label("写真から選ぶ", systemImage: "photo") }
                }
                if has {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("この写真を削除", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(al?.slotLabel(slot.k) ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
        }
        .onAppear { memo = al?.shots[slot.k] ?? "" }
        .onDisappear { saveMemo() }
        .confirmationDialog("この写真を削除しますか", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                store.deletePhoto(album: albumID, slot: slot.k)
                dismiss()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("削除すると元に戻せません。")
        }
    }

    /// メモは、閉じるときに保存する(保存ボタンは置かない)
    private func saveMemo() {
        guard let old = store.album(albumID)?.shots[slot.k] else { return }
        let new = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        if new != old { store.setMemo(new, album: albumID, slot: slot.k) }
    }

    /// このシートを閉じてから、カメラか写真の選択を開く(シートの上には重ねられないため)
    private func open(camera: Bool) {
        let t = ShotTarget(albumID: albumID, k: slot.k)
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if camera { capture.camera = t } else { capture.picker = t }
        }
    }
}

/// 名前と表紙の色の変更、アルバムの削除
struct EditAlbumSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let albumID: String
    @State private var name = ""
    @State private var cover = "green"
    @State private var error = ""
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名前", text: $name)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("はじまりの日と間隔は、写真の並びがずれるので変えられません。")
                        if !error.isEmpty { Text(error).foregroundStyle(Theme.bad) }
                    }
                }
                Section("表紙の色") {
                    CoverSwatches(selection: $cover)
                }
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("このアルバムを削除", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("アルバムを編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
        .onAppear {
            if let al = store.album(albumID) {
                name = al.name
                cover = al.coverID
            }
        }
        .confirmationDialog("アルバムと中の写真をすべて削除しますか", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteAlbum(albumID) }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("削除すると元に戻せません。")
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty {
            error = "名前を入れてください。"
            return
        }
        store.update(albumID, name: String(n.prefix(30)), cover: cover)
        dismiss()
    }
}
