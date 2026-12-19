// palette.mjs が書き出す。手で直さない(色を変えるときは design/palette.mjs の KEYS を直して node palette.mjs)
import SwiftUI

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
    static let greenWash = Theme.dyn(0xECF1EE, 0x002710)
    static let greenText = Theme.dyn(0x4E7F66, 0x709883)
    static let navyWash = Theme.dyn(0xECF0F6, 0x031B58)
    static let navyText = Theme.dyn(0x5B75A9, 0x7990BA)
    static let wineWash = Theme.dyn(0xF8ECED, 0x4B0004)
    static let wineText = Theme.dyn(0xB35A63, 0xC57A80)
    static let ochreWash = Theme.dyn(0xF5EEE2, 0x3F1300)
    static let ochreText = Theme.dyn(0x9C6C00, 0xB78729)
    static let slateWash = Theme.dyn(0xEDF1F3, 0x002434)
    static let slateText = Theme.dyn(0x58798C, 0x7993A2)
    static let sumiWash = Theme.dyn(0xEFEFF0, 0x212126)
    static let sumiText = Theme.dyn(0x747579, 0x8F8F92)
    static let stamp = Color(UIColor(hex: 0xFF8A1F))
    static let covers: [(id: String, name: String, color: Color)] = [
        ("green", "深緑", Color(UIColor(hex: 0x246145))),
        ("navy", "紺", Color(UIColor(hex: 0x375592))),
        ("wine", "えんじ", Color(UIColor(hex: 0x9C2E40))),
        ("ochre", "黄土", Color(UIColor(hex: 0x7B4C00))),
        ("slate", "灰青", Color(UIColor(hex: 0x385A6D))),
        ("sumi", "墨", Color(UIColor(hex: 0x56565B))),
    ]
}
