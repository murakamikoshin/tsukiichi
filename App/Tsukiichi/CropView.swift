import SwiftUI
import UIKit

/// 写真アプリから選んだ1枚の位置合わせ。指で動かし、つまんで拡大して、前回と同じ構図にそろえる
struct CropScreen: View {
    let title: String
    let source: UIImage
    let ghost: UIImage?
    let ghostLabel: String?
    let onDone: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var offsetStart: CGSize = .zero
    @State private var opacity = 0.4
    @State private var side: CGFloat = 0
    @State private var placed = false

    var body: some View {
        // 写真の選択を閉じた直後に開くと、上の安全な領域が 0 と報告されて、題が時計に重なることがある。
        // そのときは、ウインドウの値との差だけ下げる
        GeometryReader { outer in
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, max(0, Self.windowTopInset - outer.safeAreaInsets.top))
        }
        .background(Color.black.ignoresSafeArea())
        .tint(Theme.ink)
        .preferredColorScheme(.dark)
    }

    private static var windowTopInset: CGFloat {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.safeAreaInsets.top ?? 0
    }

    private var content: some View {
        VStack(spacing: 16) {
            DarkHeader(title: title)
            GeometryReader { geo in
                let s = geo.size.width
                ZStack(alignment: .topLeading) {
                    Color.black
                    Image(uiImage: source)
                        .resizable()
                        .frame(width: source.size.width * scale(s), height: source.size.height * scale(s))
                        .offset(offset)
                    if let ghost {
                        Image(uiImage: ghost).resizable().frame(width: s, height: s).opacity(opacity).allowsHitTesting(false)
                    }
                }
                .frame(width: s, height: s, alignment: .topLeading)
                .clipped()
                .contentShape(Rectangle())
                .gesture(drag(s).simultaneously(with: pinch(s)))
                .onAppear {
                    side = s
                    if !placed {
                        placed = true
                        offset = clamp(CGSize(width: (s - source.size.width * scale(s)) / 2,
                                              height: (s - source.size.height * scale(s)) / 2), s)
                        offsetStart = offset
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 16) {
                Text(ghostLabel.map { "薄く見えているのが\($0)の写真です。指で動かして同じ構図にそろえます。" } ?? "指で動かして、残したい範囲を決めます。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mute)
                VStack(spacing: 8) {
                    HStack(spacing: 12) {
                        Text("拡大").font(.subheadline).foregroundStyle(Theme.mute).frame(width: 96, alignment: .leading)
                        Slider(value: Binding(get: { zoom }, set: { setZoom($0, side); zoomStart = zoom }), in: 1...4)
                    }
                    if ghost != nil {
                        HStack(spacing: 12) {
                            Text("前回を重ねる").font(.subheadline).foregroundStyle(Theme.mute).frame(width: 96, alignment: .leading)
                            Slider(value: $opacity, in: 0...0.8)
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button("やめる") { dismiss() }.buttonStyle(AppButton())
                    Button("この位置で保存") {
                        onDone(render())
                        dismiss()
                    }
                    .buttonStyle(AppButton(kind: .fill))
                    .disabled(side == 0)
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
    }

    /// 画面上の倍率。zoom が 1 のとき、短い辺が枠ぴったりになる
    private func scale(_ s: CGFloat) -> CGFloat {
        s / min(source.size.width, source.size.height) * zoom
    }

    /// 写真が枠からはみ出して黒が見えないように止める
    private func clamp(_ o: CGSize, _ s: CGFloat) -> CGSize {
        let w = source.size.width * scale(s), h = source.size.height * scale(s)
        return CGSize(width: min(0, max(s - w, o.width)), height: min(0, max(s - h, o.height)))
    }

    /// 枠のまんなかを中心に拡大する
    private func setZoom(_ z: CGFloat, _ s: CGFloat) {
        guard s > 0 else { return }
        let old = scale(s)
        let cx = (s / 2 - offset.width) / old, cy = (s / 2 - offset.height) / old
        zoom = min(4, max(1, z))
        let new = scale(s)
        offset = clamp(CGSize(width: s / 2 - cx * new, height: s / 2 - cy * new), s)
        offsetStart = offset
    }

    private func drag(_ s: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { v in
                offset = clamp(CGSize(width: offsetStart.width + v.translation.width,
                                      height: offsetStart.height + v.translation.height), s)
            }
            .onEnded { _ in offsetStart = offset }
    }

    private func pinch(_ s: CGFloat) -> some Gesture {
        MagnificationGesture()
            .onChanged { v in setZoom(zoomStart * v, s) }
            .onEnded { _ in zoomStart = zoom }
    }

    private func render() -> UIImage {
        let sc = scale(side)
        let rect = CGRect(x: -offset.width / sc, y: -offset.height / sc, width: side / sc, height: side / sc)
        return source.square(from: rect, side: Store.photoSide)
    }
}
