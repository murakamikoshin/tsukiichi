import SwiftUI
import UIKit

/// アルバムと写真の保存。すべて端末の中(アプリの書類フォルダ)だけに置く。
/// albums.json にアルバムの一覧、photos/ に 1080px の正方形 JPEG を1枠1枚。
@MainActor
final class Store: ObservableObject {
    @Published private(set) var albums: [Album] = []
    /// 写真が差し替わったら増やす。画像を表示している画面を描き直させる
    @Published private(set) var photoRev = 0
    /// 通知から開いたときに表示するアルバム
    @Published var openAlbumID: String?
    /// いま保存したばかりの写真("アルバムID_枠")。現像の動きを1回だけ見せるために使う
    @Published private(set) var freshKey: String?
    /// 通知を出す時刻(時)
    var notifyHour: Int {
        get { UserDefaults.standard.object(forKey: "notifyHour") as? Int ?? 9 }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "notifyHour")
            rescheduleNotifications()
        }
    }

    nonisolated static let freeAlbums = 1
    nonisolated static let photoSide: CGFloat = 1080

    private let dir: URL
    private let photoDir: URL
    private let cache = NSCache<NSString, UIImage>()

    init() {
        dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        photoDir = dir.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
        load()
    }

    // MARK: アルバム

    private var fileURL: URL { dir.appendingPathComponent("albums.json") }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        albums = (try? dec.decode([Album].self, from: data)) ?? []
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(albums) {
            try? data.write(to: fileURL, options: .atomic)
        }
        Notifier.reschedule(albums: albums, hour: notifyHour)
    }

    func album(_ id: String) -> Album? { albums.first(where: { $0.id == id }) }

    @discardableResult
    func addAlbum(name: String, kind: Kind, iv: Interval, start: Date, cover: String) -> Album {
        let c = Cal.cal.dateComponents([.year, .month, .day], from: start)
        var al = Album(id: UUID().uuidString, name: name, kind: kind, iv: iv,
                       year: c.year ?? 2000, month: c.month ?? 1, day: c.day ?? 1, created: Date())
        al.cover = cover
        albums.insert(al, at: 0)
        save()
        return al
    }

    func update(_ id: String, name: String, cover: String) {
        guard let i = albums.firstIndex(where: { $0.id == id }) else { return }
        albums[i].name = name
        albums[i].cover = cover
        save()
    }

    func deleteAlbum(_ id: String) {
        guard let i = albums.firstIndex(where: { $0.id == id }) else { return }
        for k in albums[i].shots.keys { removeFile(id, k) }
        albums.remove(at: i)
        save()
    }

    func rescheduleNotifications() {
        Notifier.reschedule(albums: albums, hour: notifyHour)
    }

    // MARK: 写真

    private func url(_ aid: String, _ k: Int) -> URL {
        photoDir.appendingPathComponent("\(aid)_\(k).jpg")
    }

    private func removeFile(_ aid: String, _ k: Int) {
        try? FileManager.default.removeItem(at: url(aid, k))
        cache.removeObject(forKey: "\(aid)_\(k)" as NSString)
    }

    func image(_ aid: String, _ k: Int) -> UIImage? {
        let key = "\(aid)_\(k)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let img = UIImage(contentsOfFile: url(aid, k).path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    /// 正方形に切り抜いた画像を、その枠の1枚として保存する。失敗したら false
    func savePhoto(_ img: UIImage, album aid: String, slot k: Int) -> Bool {
        guard let i = albums.firstIndex(where: { $0.id == aid }),
              let data = img.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try data.write(to: url(aid, k), options: .atomic)
        } catch {
            return false
        }
        cache.removeObject(forKey: "\(aid)_\(k)" as NSString)
        if albums[i].shots[k] == nil { albums[i].shots[k] = "" }
        photoRev += 1
        let key = "\(aid)_\(k)"
        freshKey = key
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.freshKey == key { self?.freshKey = nil }
        }
        save()
        return true
    }

    func setMemo(_ memo: String, album aid: String, slot k: Int) {
        guard let i = albums.firstIndex(where: { $0.id == aid }), albums[i].shots[k] != nil else { return }
        albums[i].shots[k] = String(memo.prefix(60))
        save()
    }

    func deletePhoto(album aid: String, slot k: Int) {
        guard let i = albums.firstIndex(where: { $0.id == aid }) else { return }
        albums[i].shots[k] = nil
        removeFile(aid, k)
        photoRev += 1
        save()
    }

    /// 位置合わせで重ねる写真。その枠より前でいちばん新しい1枚、なければ後ろでいちばん近い1枚
    func ghost(album aid: String, slot k: Int) -> (image: UIImage, k: Int)? {
        guard let al = album(aid) else { return nil }
        let keys = al.shotKeys
        guard let gk = keys.last(where: { $0 < k }) ?? keys.first(where: { $0 > k }),
              let img = image(aid, gk) else { return nil }
        return (img, gk)
    }
}

extension UIImage {
    /// 向きの情報を画素に焼き込んで、常に「上が上」の画像にする
    func upright() -> UIImage {
        if imageOrientation == .up { return self }
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = scale
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// 画像の中の rect(ポイント単位)を、1辺 side ピクセルの正方形に描き出す
    func square(from rect: CGRect, side: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        fmt.opaque = true
        let s = side / rect.width
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
            draw(in: CGRect(x: -rect.minX * s, y: -rect.minY * s, width: size.width * s, height: size.height * s))
        }
    }

    /// まんなかの正方形
    func centerSquare(side: CGFloat) -> UIImage {
        let m = min(size.width, size.height)
        return square(from: CGRect(x: (size.width - m) / 2, y: (size.height - m) / 2, width: m, height: m), side: side)
    }
}
