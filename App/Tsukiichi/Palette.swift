// design/palette.mjs が書き出す。手で直さない(色を変えるときは KEYS を直して node palette.mjs、できたものを App/Tsukiichi/ に置く)
import SwiftUI
import UIKit

enum Palette {
    static let bg = Theme.dyn(0xFFFFFF, 0x000000)
    static let surface = Theme.dyn(0xF5F6F6, 0x1A1D21)
    static let line = Theme.dyn(0xE2E3E4, 0x2B2F33)
    static let border = Theme.dyn(0x8F9296, 0x585C60)
    static let mute = Theme.dyn(0x676A6F, 0x888C90)
    static let ink = Theme.dyn(0x1E2226, 0xE0E1E2)
    static let today = Theme.dyn(0xF56000, 0xFF6E17)
    static let todayText = Theme.dyn(0xD44100, 0xFF6E17)
    static let bad = Theme.dyn(0xDB3527, 0xDB3829)
    /// 写真の上の日付。オレンジは日付にだけ使う
    static let stamp = Color(UIColor(hex: 0xFF8A1F))

    /// 表紙の色。白文字が 7:1 以上で読める濃さにそろえてある
    struct Cover: Identifiable {
        let id: String
        let name: String
        let color: Color
        /// 写真のない枠の地の色
        let wash: Color
    }
    static let covers: [Cover] = [
        Cover(id: "green", name: "深緑", color: Color(UIColor(hex: 0x246145)), wash: Theme.dyn(0xECF1EE, 0x002710)),
        Cover(id: "navy", name: "紺", color: Color(UIColor(hex: 0x375592)), wash: Theme.dyn(0xECF0F6, 0x031B58)),
        Cover(id: "wine", name: "えんじ", color: Color(UIColor(hex: 0x9C2E40)), wash: Theme.dyn(0xF8ECED, 0x4B0004)),
        Cover(id: "ochre", name: "黄土", color: Color(UIColor(hex: 0x7B4C00)), wash: Theme.dyn(0xF5EEE2, 0x3F1300)),
        Cover(id: "slate", name: "灰青", color: Color(UIColor(hex: 0x385A6D)), wash: Theme.dyn(0xEDF1F3, 0x002434)),
        Cover(id: "sumi", name: "墨", color: Color(UIColor(hex: 0x56565B)), wash: Theme.dyn(0xEFEFF0, 0x212126)),
    ]
    static func cover(_ id: String) -> Cover { covers.first(where: { $0.id == id }) ?? covers[0] }
}
