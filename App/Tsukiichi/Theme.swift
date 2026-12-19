import SwiftUI
import UIKit

/// 見た目の決まりごと。Web 版と同じ: 白い台紙、インクの黒、日付のオレンジ。
/// 文字は Zen Maru Gothic の1書体、日付と数字だけ DotGothic16。
/// 文字サイズは 12/14/16/18/20/24/30、余白は 2/4/8/12/16/24/32/40/48、角丸は 8/12/16 だけを使う。
enum Theme {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let bg = dyn(0xFFFFFF, 0x000000)
    static let surf = dyn(0xF4F4F2, 0x181818)
    static let raise = dyn(0xFFFFFF, 0x1F1F1F)
    static let ink = dyn(0x16181D, 0xF5F5F5)
    static let mute = dyn(0x5F646E, 0xA3A3A3)
    static let line = dyn(0xDEDEDA, 0x313131)
    static let acc = dyn(0xFF6A00, 0xFF7F24)
    static let accInk = Color(UIColor(hex: 0x16181D))
    static let stamp = Color(UIColor(hex: 0xFF8A1F))
    static let bad = dyn(0xB4261A, 0xFF8274)

    /// 動きはすべて同じ曲線。ゆっくり止まる
    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.5)
    static let easeFast = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// 名前つきの文字スタイル。画面ではこの名前だけを使う
enum TextStyle {
    case heading4, heading5, heading6, title2, title3, body3, body4, body6, buttonMd, buttonSm, caption3, caption5

    var size: CGFloat {
        switch self {
        case .heading4: return 30
        case .heading5: return 24
        case .heading6: return 20
        case .title2: return 18
        case .title3, .body3, .buttonMd: return 16
        case .body4, .body6, .buttonSm: return 14
        case .caption3, .caption5: return 12
        }
    }
    var lineHeight: CGFloat {
        switch self {
        case .heading4: return 36
        case .heading5: return 32
        case .heading6, .title2: return 28
        case .title3, .body3, .buttonMd: return 24
        case .body4, .body6, .buttonSm: return 20
        case .caption3, .caption5: return 16
        }
    }
    var fontName: String {
        switch self {
        case .heading4, .heading5, .heading6, .body4, .buttonMd, .buttonSm, .caption3: return "ZenMaruGothic-Bold"
        case .title2, .title3: return "ZenMaruGothic-Medium"
        case .body3, .body6, .caption5: return "ZenMaruGothic-Regular"
        }
    }
    var relativeTo: Font.TextStyle {
        switch self {
        case .heading4, .heading5: return .title
        case .heading6, .title2: return .title3
        case .caption3, .caption5: return .caption
        default: return .body
        }
    }
}

extension View {
    func style(_ s: TextStyle) -> some View {
        self.font(.custom(s.fontName, size: s.size, relativeTo: s.relativeTo))
            .lineSpacing(max(0, s.lineHeight - s.size * 1.3))
    }

    /// 日付と数字のドット文字
    func dot(_ size: CGFloat) -> some View {
        self.font(.custom("DotGothic16-Regular", size: size)).monospacedDigit()
    }
}

/// ボタン。押すと少し縮む
struct AppButton: ButtonStyle {
    enum Kind { case primary, dark, plain, quiet, danger }
    var kind: Kind = .plain
    var small = false
    var wide = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .style(small ? .buttonSm : .buttonMd)
            .foregroundStyle(fg)
            .padding(.vertical, small ? 4 : 8)
            .padding(.horizontal, 12)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: small ? 36 : 44)
            .background(bgColor, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(border, lineWidth: 1))
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.easeFast, value: configuration.isPressed)
            .contentShape(Rectangle())
    }

    private var fg: Color {
        switch kind {
        case .primary: return Theme.accInk
        case .dark: return Theme.bg
        case .danger: return Theme.bad
        default: return Theme.ink
        }
    }
    private var bgColor: Color {
        switch kind {
        case .primary: return Theme.acc
        case .dark: return Theme.ink
        case .plain: return Theme.raise
        case .quiet, .danger: return .clear
        }
    }
    private var border: Color {
        switch kind {
        case .plain: return Theme.line
        default: return .clear
        }
    }
}

/// 小さなラベル
struct Tag: View {
    enum Kind { case normal, hot, pro }
    let text: String
    var kind: Kind = .normal

    var body: some View {
        Text(text)
            .style(.caption3)
            .foregroundStyle(kind == .hot ? Theme.accInk : kind == .pro ? Theme.bg : Theme.mute)
            .padding(.vertical, 2)
            .padding(.horizontal, 8)
            .background(kind == .hot ? Theme.acc : kind == .pro ? Theme.ink : Color.clear, in: Capsule())
            .overlay(Capsule().strokeBorder(kind == .normal ? Theme.line : Color.clear, lineWidth: 1))
            .fixedSize()
    }
}

/// 写真プリント。右下にオレンジの日付が焼き込まれる
struct PrintView: View {
    let image: UIImage
    let date: Date
    var stampSize: CGFloat = 12
    var radius: CGFloat = 12

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .bottomTrailing) {
                Text(Cal.stamp(date))
                    .dot(stampSize)
                    .foregroundStyle(Theme.stamp)
                    .shadow(color: .black.opacity(0.7), radius: 2)
                    .padding(.trailing, 8)
                    .padding(.bottom, 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .accessibilityHidden(true)
    }
}

/// まだ写真がない枠
struct EmptyPrint: View {
    let text: String
    var today = false
    var radius: CGFloat = 12

    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .strokeBorder(today ? Theme.acc : Theme.line, style: StrokeStyle(lineWidth: today ? 2 : 1, dash: today ? [] : [4, 4]))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Text(text).style(.body4).foregroundStyle(today ? Theme.ink : Theme.mute).multilineTextAlignment(.center).padding(8)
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
                    .style(.body4)
                    .foregroundStyle(Theme.bg)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(Theme.ink, in: Capsule())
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
