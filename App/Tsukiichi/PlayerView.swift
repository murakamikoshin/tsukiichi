import SwiftUI
import UIKit

/// タイムラプス。たまった写真を順番に切り替えて見せる。動画にして保存もできる。写真に集中できるよう、暗い画面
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
        VStack(spacing: 16) {
            DarkHeader(title: album.name, sub: summary) { dismiss() }
            VStack(spacing: 0) {
                stage
                HStack(spacing: 2) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { i, _ in
                        Rectangle().fill(i <= index ? Theme.stamp : Theme.line).frame(height: 3)
                    }
                }
            }
            HStack(spacing: 16) {
                Button { playing.toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.bg)
                        .frame(width: 56, height: 56)
                        .background(Theme.ink, in: Circle())
                }
                .buttonStyle(PressFade())
                .accessibilityLabel(playing ? "止める" : "再生する")
                Picker("速さ", selection: $speed) {
                    Text("ゆっくり").tag(1.3)
                    Text("ふつう").tag(0.75)
                    Text("はやい").tag(0.38)
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 8) {
                Button { export() } label: { Label("動画で保存", systemImage: "film") }
                    .buttonStyle(AppButton())
                    .disabled(exporting)
                if !shop.isPro {
                    HStack(spacing: 8) {
                        Text("無料プランの動画には、左下にアプリ名が入ります。").font(.caption).foregroundStyle(Theme.mute)
                        Button("Proを見る") { showPro = true }.font(.caption.bold())
                    }
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .background(Color.black.ignoresSafeArea())
        .overlay { if exporting { exportOverlay } }
        .task(id: "\(playing)-\(speed)-\(exporting)") {
            guard playing, !exporting, keys.count > 1 else { return }
            while !Task.isCancelled {
                let wait = index == keys.count - 1 ? speed * 2.2 : speed
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                if Task.isCancelled { break }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { index = (index + 1) % keys.count }
            }
        }
        .sheet(item: $shareURL) { item in ShareSheet(url: item.url) }
        .sheet(isPresented: $showPro) { ProSheet(reason: "ロゴなしの動画はProで保存できます") }
        .toast($toast)
        .preferredColorScheme(.dark)
    }

    private var summary: String {
        guard let first = keys.first, let last = keys.last else { return "" }
        return "\(album.slotLabel(first))から\(album.slotLabel(last))まで、\(keys.count)枚"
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
            Text(album.slotLabel(k)).font(.title2.bold()).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.7), radius: 4).padding(16)
        }
        .overlay(alignment: .bottomLeading) {
            if let memo = album.shots[k], !memo.isEmpty {
                Text(memo).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.8), radius: 4)
                    .padding(.leading, 16).padding(.bottom, 16).padding(.trailing, 140)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(Cal.stamp(album.slotDate(k))).stampFont(22).foregroundStyle(Theme.stamp)
                .shadow(color: .black.opacity(0.65), radius: 1).padding(16)
                .accessibilityHidden(true)
        }
        .clipped()
    }

    private var exportOverlay: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("動画を作っています").font(.headline)
                ProgressView(value: progress).tint(Theme.ink)
                Text("この画面のまま少し待ってください。").font(.subheadline).foregroundStyle(Theme.mute)
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(Theme.surf, in: RoundedRectangle(cornerRadius: 16))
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

/// 暗い画面の上の行: 左に閉じる、まんなかに題
struct DarkHeader: View {
    let title: String
    var sub: String?
    var onClose: (() -> Void)?

    var body: some View {
        ZStack {
            VStack(spacing: 2) {
                Text(title).font(.headline)
                if let sub, !sub.isEmpty { Text(sub).font(.subheadline).foregroundStyle(Theme.mute) }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 52)
            if let onClose {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("閉じる")
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .padding(.horizontal, 4)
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
        VStack(spacing: 16) {
            DarkHeader(title: album.name, sub: "まんなかの線を左右に動かします") { dismiss() }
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
                    Text(album.slotLabel(left)).font(.subheadline.bold()).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4).padding(16)
                    Text(album.slotLabel(right)).font(.subheadline.bold()).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4)
                        .frame(width: s - 16, alignment: .trailing).padding(.top, 16)
                }
                .frame(width: s, height: s)
                .clipped()
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in split = min(1, max(0, v.location.x / s)) })
                .accessibilityElement()
                .accessibilityLabel("\(album.slotLabel(left))と\(album.slotLabel(right))の見くらべ")
                .accessibilityAdjustableAction { dir in
                    split = min(1, max(0, split + (dir == .increment ? 0.1 : -0.1)))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(spacing: 0) {
                row("左", $left)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 16)
                row("右", $right)
            }
            .background(Theme.surf, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            left = album.shotKeys.first ?? 0
            right = album.shotKeys.last ?? 0
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ title: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: value) {
                ForEach(album.shotKeys, id: \.self) { k in Text(album.slotLabel(k)).tag(k) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 48)
    }
}
