import PhotosUI
import SwiftUI
import UIKit

/// 「カメラで撮る」「写真から選ぶ」から保存までの流れを、どの画面からでも同じように使うための入れ物
@MainActor
final class CaptureFlow: ObservableObject {
    struct CropItem: Identifiable {
        let target: ShotTarget
        let image: UIImage
        var id: String { target.id }
    }

    /// カメラを開く枠
    @Published var camera: ShotTarget?
    /// 写真アプリの選択を開く枠
    @Published var picker: ShotTarget?
    /// 位置合わせを開く写真
    @Published var crop: CropItem?
    @Published var loading = false
}

struct CaptureSheets: ViewModifier {
    @EnvironmentObject private var store: Store
    @ObservedObject var flow: CaptureFlow
    @Binding var toast: String?

    @State private var picked: PhotosPickerItem?
    @State private var pickTarget: ShotTarget?

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $flow.camera) { t in
                let ghost = store.ghost(album: t.albumID, slot: t.k)
                let al = store.album(t.albumID)
                CameraScreen(title: "\(al?.slotLabel(t.k) ?? "")の1枚を撮る",
                             ghost: ghost?.image,
                             ghostLabel: ghost.flatMap { g in al?.slotLabel(g.k) }) { img in
                    save(img, t)
                }
            }
            .fullScreenCover(item: $flow.crop) { item in
                let ghost = store.ghost(album: item.target.albumID, slot: item.target.k)
                let al = store.album(item.target.albumID)
                CropScreen(title: "\(al?.slotLabel(item.target.k) ?? "")の位置を合わせる",
                           source: item.image,
                           ghost: ghost?.image,
                           ghostLabel: ghost.flatMap { g in al?.slotLabel(g.k) }) { img in
                    save(img, item.target)
                }
            }
            .photosPicker(isPresented: Binding(get: { flow.picker != nil },
                                               set: { if !$0 { flow.picker = nil } }),
                          selection: $picked, matching: .images)
            .onChange(of: flow.picker) { _, t in if let t { pickTarget = t } }
            .onChange(of: picked) { _, item in
                guard let item, let target = pickTarget else { return }
                picked = nil
                flow.loading = true
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    flow.loading = false
                    if let data, let img = UIImage(data: data) {
                        // 選択の画面が閉じきってから、位置合わせを開く
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        flow.crop = CaptureFlow.CropItem(target: target, image: img.upright().limited(to: 3000))
                    } else {
                        toast = "この写真は読み込めませんでした。別の写真を選んでください。"
                    }
                }
            }
    }

    private func save(_ img: UIImage, _ t: ShotTarget) {
        if store.savePhoto(img, album: t.albumID, slot: t.k) {
            toast = "\(store.album(t.albumID)?.slotLabel(t.k) ?? "")の1枚を保存しました"
        } else {
            toast = "保存できませんでした。iPhoneの空き容量を確認してください。"
        }
    }
}

extension UIImage {
    /// 長い辺が max ピクセルを超える写真を縮める(大きすぎる写真でメモリを使いすぎないため)
    func limited(to max: CGFloat) -> UIImage {
        let longSide = Swift.max(size.width, size.height) * scale
        if longSide <= max { return self }
        let r = max / longSide
        let target = CGSize(width: size.width * scale * r, height: size.height * scale * r)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: target, format: fmt).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
