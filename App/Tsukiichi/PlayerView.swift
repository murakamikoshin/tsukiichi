import SwiftUI
import UIKit

/// タイムラプス。たまった写真を順番に切り替えて見せる。動画にして保存もできる
struct PlayerView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var shop: Purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let album: Album

    @State private var index = 0
    @State private var playing = true
    @State private var speed = 0.75
    @State private var exporting = false
    @State private var progress = 0.0
    @State private var shareURL: ShareItem?
    @State private var toast: String?
    @State private var showPro = false

    private var keys: [Int] { album.shotKeys }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(album.name).style(.heading6).foregroundStyle(Theme.ink)
                    if let first = keys.first, let last = keys.last {
                        Text("\(keys.count)枚。\(album.slotLabel(first))から\(album.slotLabel(last))まで")
                            .style(.body6).foregroundStyle(Theme.mute)
                    }
                }
                Spacer()
                Button("閉じる") { dismiss() }.buttonStyle(AppButton(small: true, wide: false))
            }
            VStack(spacing: 12) {
                stage
                HStack(spacing: 2) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { i, _ in
                        Capsule().fill(i <= index ? Theme.acc : Theme.line).frame(height: 4)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("速さ").style(.body4).foregroundStyle(Theme.mute)
                HStack(spacing: 8) {
                    speedChip("ゆっくり", 1.3)
                    speedChip("ふつう", 0.75)
                    speedChip("はやい", 0.38)
                }
            }
            HStack(spacing: 8) {
                Button { playing.toggle() } label: {
                    Label(playing ? "止める" : "再生する", systemImage: playing ? "pause" : "play")
                }
                .buttonStyle(AppButton())
                Button { export() } label: { Label("動画で保存", systemImage: "film") }
                    .buttonStyle(AppButton(kind: .dark))
                    .disabled(exporting)
            }
            if !shop.isPro {
                HStack(spacing: 8) {
                    Text("無料プランの動画には、左下にアプリ名が入ります。").style(.caption5).foregroundStyle(Theme.mute)
                    Button("Proを見る") { showPro = true }.style(.caption3).foregroundStyle(Theme.ink)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Theme.bg.ignoresSafeArea())
        .overlay { if exporting { exportOverlay } }
        .task(id: "\(playing)-\(speed)-\(exporting)") {
            guard playing, !exporting, keys.count > 1 else { return }
            while !Task.isCancelled {
                let wait = index == keys.count - 1 ? speed * 2.2 : speed
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                if Task.isCancelled { break }
                withAnimation(reduceMotion ? nil : Theme.easeFast) { index = (index + 1) % keys.count }
            }
        }
        .sheet(item: $shareURL) { item in ShareSheet(url: item.url) }
        .sheet(isPresented: $showPro) { ProSheet(reason: "ロゴなしの動画はProで保存できます") }
        .toast($toast)
    }

    private var stage: some View {
        let k = keys.isEmpty ? 0 : keys[min(index, keys.count - 1)]
        return ZStack {
            Color.black
            if let img = store.image(album.id, k) {
                Image(uiImage: img).resizable().scaledToFill().id(k).transition(.opacity)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            Text(album.slotLabel(k)).style(.heading5).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.7), radius: 4).padding(.leading, 16).padding(.top, 12)
        }
        .overlay(alignment: .bottomLeading) {
            if let memo = album.shots[k], !memo.isEmpty {
                Text(memo).style(.body4).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.8), radius: 4).padding(.leading, 16).padding(.bottom, 12).padding(.trailing, 120)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(Cal.stamp(album.slotDate(k))).dot(16).foregroundStyle(Theme.stamp)
                .shadow(color: .black.opacity(0.7), radius: 2).padding(.trailing, 16).padding(.bottom, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func speedChip(_ name: String, _ value: Double) -> some View {
        let on = speed == value
        return Button { speed = value } label: {
            Text(name).style(.buttonSm).foregroundStyle(on ? Theme.bg : Theme.ink)
                .padding(.vertical, 8).padding(.horizontal, 16)
                .background(on ? Theme.ink : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 1))
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var exportOverlay: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("動画を作っています").style(.title3).foregroundStyle(Theme.ink)
                ProgressView(value: progress).tint(Theme.acc)
                Text("この画面のまま少し待ってください。").style(.caption5).foregroundStyle(Theme.mute)
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(Theme.raise, in: RoundedRectangle(cornerRadius: 16))
            .padding(16)
        }
    }

    private func export() {
        let frames: [Timelapse.Frame] = keys.compactMap { k in
            guard let img = store.image(album.id, k) else { return nil }
            return Timelapse.Frame(image: img, label: album.slotLabel(k), stamp: Cal.stamp(album.slotDate(k)), memo: album.shots[k] ?? "")
        }
        guard frames.count > 1 else { return }
        exporting = true
        progress = 0
        let watermark = !shop.isPro
        let hold = speed
        Task {
            do {
                let url = try await Timelapse.export(frames: frames, hold: hold, watermark: watermark) { p in progress = p }
                exporting = false
                shareURL = ShareItem(url: url)
            } catch {
                exporting = false
                toast = "動画を作れませんでした。iPhoneの空き容量を確認して、もう一度試してください。"
            }
        }
    }
}

struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// iOS の共有シート。「ビデオを保存」で写真アプリに入る
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// 見くらべ。2枚を重ねて、まんなかの線を左右に動かす
struct CompareView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let album: Album
    @State private var left = 0
    @State private var right = 0
    @State private var split: CGFloat = 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(album.name).style(.heading6).foregroundStyle(Theme.ink)
                    Text("まんなかの線を左右に動かします。").style(.body6).foregroundStyle(Theme.mute)
                }
                Spacer()
                Button("閉じる") { dismiss() }.buttonStyle(AppButton(small: true, wide: false))
            }
            GeometryReader { geo in
                let s = geo.size.width
                ZStack(alignment: .topLeading) {
                    Color.black
                    if let b = store.image(album.id, right) {
                        Image(uiImage: b).resizable().frame(width: s, height: s)
                    }
                    if let a = store.image(album.id, left) {
                        Image(uiImage: a).resizable().frame(width: s, height: s)
                            .mask(alignment: .leading) { Rectangle().frame(width: s * split) }
                    }
                    Rectangle().fill(.white).frame(width: 2, height: s).offset(x: s * split - 1)
                    Circle().fill(.white).frame(width: 32, height: 32)
                        .shadow(color: .black.opacity(0.5), radius: 3)
                        .offset(x: s * split - 16, y: s / 2 - 16)
                    Text(album.slotLabel(left)).style(.body4).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4).padding(.leading, 16).padding(.top, 12)
                    Text(album.slotLabel(right)).style(.body4).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4)
                        .frame(width: s - 16, alignment: .trailing).padding(.top, 12)
                }
                .frame(width: s, height: s)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in split = min(1, max(0, v.location.x / s)) })
                .accessibilityElement()
                .accessibilityLabel("\(album.slotLabel(left))と\(album.slotLabel(right))の見くらべ")
                .accessibilityAdjustableAction { dir in
                    split = min(1, max(0, split + (dir == .increment ? 0.1 : -0.1)))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            HStack(spacing: 8) {
                picker("左", $left)
                picker("右", $right)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Theme.bg.ignoresSafeArea())
        .onAppear {
            left = album.shotKeys.first ?? 0
            right = album.shotKeys.last ?? 0
        }
    }

    private func picker(_ title: String, _ value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).style(.body4).foregroundStyle(Theme.mute)
            Menu {
                ForEach(album.shotKeys, id: \.self) { k in
                    Button(album.slotLabel(k)) { value.wrappedValue = k }
                }
            } label: {
                HStack {
                    Text(album.slotLabel(value.wrappedValue)).style(.body3).foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.mute)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity)
    }
}
