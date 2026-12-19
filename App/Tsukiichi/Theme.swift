import SwiftUI
import UIKit

/// 見た目の決まり(くわしくは design/DESIGN.md)。
/// - 並べ方と部品は iOS の標準(ナビゲーション、フォーム、シート、切り替え)。文字も端末の書体で、文字サイズの設定に従う
/// - 見せ場は2つ: 布張りのアルバムの表紙の色と、フィルムカメラの日付の焼き込み
/// - オレンジは日付にだけ使う(写真の上の焼き込みと「今日」の印)。ボタンには使わない
/// - 色は Palette.swift(design/palette.mjs が計算して書き出す)
enum Theme {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let bg = Palette.bg
    static let surf = Palette.surface
    static let line = Palette.line
    static let mute = Palette.mute
    static let ink = Palette.ink
    static let today = Palette.today
    static let todayText = Palette.todayText
    static let bad = Palette.bad
    static let stamp = Palette.stamp

    /// 開く・閉じるの動き。すっと出て、ゆっくり止まる
    static let ease = Animation.timingCurve(0, 0, 0, 1, duration: 0.45)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension View {
    /// 日付の焼き込みの書体(7セグメント)。数字と「!」(消灯の空き)だけに使う
    func stampFont(_ size: CGFloat) -> some View {
        font(.custom("DSEG7Classic-Bold", fixedSize: size))
    }
}

/// ボタン。形は1つ、色の役割だけが違う
struct AppButton: ButtonStyle {
    enum Kind {
        /// いちばん進めたい操作。文字色で塗る
        case fill
        /// ふつうの操作。うすい面
        case gray
        /// 取り消せない操作
        case danger
        /// 表紙の色の上: 白で塗り、文字が表紙の色
        case onCover(Color)
        /// 表紙の色の上の、2つ目の操作
        case onCoverGhost
    }
    var kind: Kind = .gray
    var wide = true

    func makeBody(configuration: Configuration) -> some View {
        Face(kind: kind, wide: wide, pressed: configuration.isPressed, label: configuration.label)
    }

    private struct Face<Content: View>: View {
        let kind: Kind
        let wide: Bool
        let pressed: Bool
        let label: Content
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            label
                .font(.body.weight(.semibold))
                .foregroundStyle(fg)
                .padding(.horizontal, 16)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
                .opacity(enabled ? (pressed ? 0.55 : 1) : 0.35)
                .contentShape(Rectangle())
        }

        private var fg: Color {
            switch kind {
            case .fill: return Theme.bg
            case .gray: return Theme.ink
            case .danger: return Theme.bad
            case .onCover(let c): return c
            case .onCoverGhost: return .white
            }
        }
        private var fill: Color {
            switch kind {
            case .fill: return Theme.ink
            case .gray, .danger: return Theme.surf
            case .onCover: return .white
            case .onCoverGhost: return .white.opacity(0.18)
            }
        }
    }
}

/// 押している間だけ薄くなる(表紙や写真の枠など、面そのものを押すとき)
struct PressFade: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// 写真プリント。右下にオレンジの日付が焼き込まれる
struct PrintView: View {
    let image: UIImage
    let date: Date
    var radius: CGFloat = 5

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Text(Cal.stamp(date))
                        .stampFont(max(9, geo.size.width * 0.08))
                        .foregroundStyle(Theme.stamp)
                        .shadow(color: .black.opacity(0.65), radius: 1)
                        .padding(.trailing, geo.size.width * 0.06)
                        .padding(.bottom, geo.size.width * 0.05)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .accessibilityHidden(true)
    }
}

/// 保存したばかりの写真が、現像されるように浮かび上がる。動きの見せ場はここだけ
struct Develop: ViewModifier {
    let active: Bool
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = active && !done && !reduceMotion
        content
            .brightness(on ? 0.6 : 0)
            .saturation(on ? 0.1 : 1)
            .blur(radius: on ? 3 : 0)
            .onAppear {
                if active { withAnimation(.easeOut(duration: 1.6)) { done = true } }
            }
    }
}

/// 表紙の色を選ぶ丸
struct CoverSwatches: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Palette.covers) { c in
                Button { selection = c.id } label: {
                    Circle().fill(c.color)
                        .frame(width: 32, height: 32)
                        .frame(width: 44, height: 44)
                        .overlay {
                            if selection == c.id { Circle().strokeBorder(Theme.ink, lineWidth: 2).frame(width: 42, height: 42) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(selection == c.id ? .isSelected : [])
            }
        }
    }
}

/// 「今日は○○の日」のときに出る、撮る・選ぶの2つのボタン(表紙の色の上に置く)
struct DueButtons: View {
    let cover: Color
    let onShoot: () -> Void
    let onPick: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onShoot) { Label("撮る", systemImage: "camera") }
                .buttonStyle(AppButton(kind: .onCover(cover)))
            Button(action: onPick) { Label("写真から選ぶ", systemImage: "photo") }
                .buttonStyle(AppButton(kind: .onCoverGhost))
        }
    }
}

extension View {
    /// 表紙の色の画面でのナビゲーションバー。
    /// iOS 26 はガラスのバーが下の色に合わせるので何もしない。それより前は、バーを表紙の色で塗って文字を白にする
    @ViewBuilder func coverBar(_ color: Color) -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            self.toolbarBackground(color, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

/// 下から短く出る知らせ
struct Toast: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let m = message {
                Text(m)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.bg)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(Theme.ink, in: RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                    .padding(.bottom, 24)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: m) {
                        try? await Task.sleep(nanoseconds: 2_600_000_000)
                        withAnimation(Theme.ease) { message = nil }
                    }
            }
        }
        .animation(Theme.ease, value: message)
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View { modifier(Toast(message: message)) }
}
