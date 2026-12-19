import SwiftUI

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

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)]

    var body: some View {
        Group {
            if let al = store.album(albumID) {
                content(al)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: phase) { _, new in if new == .active { today = Cal.today() } }
    }

    private func content(_ al: Album) -> some View {
        let past = al.pastSlots(today: today)
        let next = al.nextSlot(today: today)
        let due = al.dueSlot(today: today)
        let count = al.shots.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Button { dismiss() } label: { Label("一覧", systemImage: "chevron.left") }
                        .buttonStyle(AppButton(small: true, wide: false))
                    Spacer()
                    Button { showEdit = true } label: { Label("編集", systemImage: "pencil") }
                        .buttonStyle(AppButton(small: true, wide: false))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(al.name).style(.heading4).foregroundStyle(Theme.ink)
                    Text("\(al.kind.name)、\(al.iv.name)、\(Cal.slash(al.startDate))から。\(count)枚")
                        .style(.body6).foregroundStyle(Theme.mute)
                }
                if let due {
                    TodayCard(title: "\(al.slotLabel(due.k))の1枚を撮る", today: today) {
                        capture.camera = ShotTarget(albumID: al.id, k: due.k)
                    } onPick: {
                        capture.picker = ShotTarget(albumID: al.id, k: due.k)
                    }
                } else {
                    HStack(spacing: 12) {
                        Text("\(Cal.days(from: today, to: next.date))").dot(30).foregroundStyle(Theme.acc)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("日後が\(al.slotLabel(next.k))").style(.title3).foregroundStyle(Theme.ink)
                            Text("\(Cal.slash(next.date))に撮ります").style(.body6).foregroundStyle(Theme.mute)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Button { showPlayer = true } label: { Label("タイムラプス", systemImage: "play") }
                            .buttonStyle(AppButton(kind: .dark))
                        Button { showCompare = true } label: { Label("見くらべ", systemImage: "rectangle.split.2x1") }
                            .buttonStyle(AppButton())
                    }
                    .disabled(count < 2)
                    if count < 2 {
                        Text("2枚たまると、タイムラプスと見くらべが使えます。").style(.body6).foregroundStyle(Theme.mute)
                    }
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        EmptyPrint(text: "あと\(Cal.days(from: today, to: next.date))日").opacity(0.6)
                        Text(al.slotLabel(next.k)).style(.buttonMd).foregroundStyle(Theme.ink).padding(.top, 4)
                        Text(Cal.slash(next.date)).dot(12).foregroundStyle(Theme.mute)
                    }
                    ForEach(past.reversed()) { s in
                        Button { slot = s } label: { tile(al, s) }
                            .buttonStyle(PressScale())
                    }
                }
                .id(store.photoRev)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 48)
        }
        .sheet(item: $slot) { s in
            SlotSheet(albumID: al.id, slot: s, capture: capture)
        }
        .sheet(isPresented: $showEdit) { EditAlbumSheet(albumID: al.id) }
        .fullScreenCover(isPresented: $showPlayer) { PlayerView(album: al) }
        .fullScreenCover(isPresented: $showCompare) { CompareView(album: al) }
    }

    private func tile(_ al: Album, _ s: Slot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if al.shots[s.k] != nil, let img = store.image(al.id, s.k) {
                PrintView(image: img, date: s.date)
            } else {
                EmptyPrint(text: s.isToday ? "今日撮る" : "あとから追加", today: s.isToday)
            }
            Text(al.slotLabel(s.k)).style(.buttonMd).foregroundStyle(Theme.ink).padding(.top, 4)
            Text(Cal.slash(s.date)).dot(12).foregroundStyle(Theme.mute)
            if let memo = al.shots[s.k], !memo.isEmpty {
                Text(memo).style(.caption5).foregroundStyle(Theme.mute).multilineTextAlignment(.leading)
            }
        }
    }
}

/// 枠をタップしたときのシート。写真、メモ、撮り直し、削除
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(al?.slotLabel(slot.k) ?? "").style(.heading6).foregroundStyle(Theme.ink)
                    Text(Cal.slash(slot.date)).dot(14).foregroundStyle(Theme.mute)
                }
                if has, let img = store.image(albumID, slot.k) {
                    PrintView(image: img, date: slot.date, stampSize: 16)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ひとことメモ").style(.body4).foregroundStyle(Theme.mute)
                        TextField("はじめて寝返りした、など", text: $memo, axis: .vertical)
                            .style(.body3)
                            .lineLimit(2...3)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1))
                            .onChange(of: memo) { _, new in if new.count > 60 { memo = String(new.prefix(60)) } }
                    }
                    Button("メモを保存") {
                        store.setMemo(memo.trimmingCharacters(in: .whitespacesAndNewlines), album: albumID, slot: slot.k)
                        dismiss()
                    }
                    .buttonStyle(AppButton(kind: .primary))
                }
                HStack(spacing: 8) {
                    Button { open(camera: true) } label: { Label(has ? "撮り直す" : "カメラで撮る", systemImage: "camera") }
                        .buttonStyle(AppButton(kind: has ? .plain : .primary))
                    Button { open(camera: false) } label: { Label("写真から選ぶ", systemImage: "photo") }
                        .buttonStyle(AppButton())
                }
                if has {
                    Button { confirmDelete = true } label: { Label("この写真を削除", systemImage: "trash") }
                        .buttonStyle(AppButton(kind: .danger))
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
        .onAppear { memo = al?.shots[slot.k] ?? "" }
        .confirmationDialog("この写真を削除しますか", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                store.deletePhoto(album: albumID, slot: slot.k)
                dismiss()
            }
            Button("やめる", role: .cancel) {}
        } message: {
            Text("削除すると元に戻せません。")
        }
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

/// 名前の変更と、アルバムの削除
struct EditAlbumSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let albumID: String
    @State private var name = ""
    @State private var error = ""
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("アルバムを編集").style(.heading6).foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 4) {
                Text("名前").style(.body4).foregroundStyle(Theme.mute)
                TextField("名前", text: $name)
                    .style(.body3)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1))
            }
            Text("はじまりの日と間隔は、写真の並びがずれるので変えられません。").style(.body6).foregroundStyle(Theme.mute)
            if !error.isEmpty { Text(error).style(.body4).foregroundStyle(Theme.bad) }
            HStack(spacing: 8) {
                Button("やめる") { dismiss() }.buttonStyle(AppButton())
                Button("保存する") {
                    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if n.isEmpty { error = "名前を入れてください。"; return }
                    store.rename(albumID, to: String(n.prefix(30)))
                    dismiss()
                }
                .buttonStyle(AppButton(kind: .primary))
            }
            Button { confirmDelete = true } label: { Label("このアルバムを削除", systemImage: "trash") }
                .buttonStyle(AppButton(kind: .danger))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .background(Theme.raise.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationCornerRadius(24)
        .onAppear { name = store.album(albumID)?.name ?? "" }
        .confirmationDialog("アルバムと中の写真をすべて削除しますか", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteAlbum(albumID) }
            }
            Button("やめる", role: .cancel) {}
        } message: {
            Text("削除すると元に戻せません。")
        }
    }
}
