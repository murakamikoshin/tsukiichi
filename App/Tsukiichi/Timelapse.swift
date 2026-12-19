import AVFoundation
import UIKit

/// たまった写真を1本の動画(MP4)にする。1枚ずつ少し止まって、次の写真にふわっと切り替わる。
enum Timelapse {
    struct Frame {
        let image: UIImage
        let label: String
        let stamp: String
        let memo: String
    }

    enum Failure: Error { case setup, write }

    static let side = 1080
    static let fps: Int32 = 30

    /// hold は1枚を見せる秒数。watermark が true なら左下にアプリ名を入れる(無料プラン)
    static func export(frames: [Frame], hold: Double, watermark: Bool,
                       progress: @escaping (Double) -> Void) async throws -> URL {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    cont.resume(returning: try write(frames: frames, hold: hold, watermark: watermark, progress: progress))
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private static func write(frames: [Frame], hold: Double, watermark: Bool,
                              progress: @escaping (Double) -> Void) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("timelapse-\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: side,
            AVVideoHeightKey: side,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: side,
            kCVPixelBufferHeightKey as String: side,
        ])
        guard writer.canAdd(input) else { throw Failure.setup }
        writer.add(input)
        guard writer.startWriting() else { throw Failure.setup }
        writer.startSession(atSourceTime: .zero)

        let perPhoto = max(2, Int((hold * Double(fps)).rounded()))
        let fadeFrames = min(9, perPhoto / 2)
        let tail = Int(Double(perPhoto) * 1.4)
        let total = perPhoto * frames.count + tail

        for n in 0..<total {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
            guard let pool = adaptor.pixelBufferPool else { throw Failure.write }
            var buf: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buf)
            guard let buffer = buf else { throw Failure.write }
            let i = min(frames.count - 1, n / perPhoto)
            let into = n - i * perPhoto
            let alpha: CGFloat = i > 0 && into < fadeFrames ? CGFloat(into + 1) / CGFloat(fadeFrames + 1) : 1
            draw(into: buffer, previous: i > 0 ? frames[i - 1] : nil, current: frames[i], alpha: alpha, watermark: watermark)
            if !adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: fps)) {
                throw Failure.write
            }
            if n % 6 == 0 {
                let p = Double(n) / Double(total)
                DispatchQueue.main.async { progress(p) }
            }
        }
        input.markAsFinished()
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting { sem.signal() }
        sem.wait()
        guard writer.status == .completed else { throw Failure.write }
        DispatchQueue.main.async { progress(1) }
        return url
    }

    private static func draw(into buffer: CVPixelBuffer, previous: Frame?, current: Frame, alpha: CGFloat, watermark: Bool) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let s = CGFloat(side)
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: side, height: side,
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return }
        // UIKit の描画(左上が原点)に合わせる
        ctx.translateBy(x: 0, y: s)
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }

        let full = CGRect(x: 0, y: 0, width: s, height: s)
        UIColor.black.setFill()
        UIRectFill(full)
        if let previous, alpha < 1 { previous.image.draw(in: full) }
        current.image.draw(in: full, blendMode: .normal, alpha: alpha)

        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
        shadow.shadowBlurRadius = 10
        func text(_ str: String, font: UIFont?, color: UIColor, at p: CGPoint, right: Bool = false) {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font ?? UIFont.boldSystemFont(ofSize: 40), .foregroundColor: color, .shadow: shadow,
            ]
            let ns = str as NSString
            let size = ns.size(withAttributes: attrs)
            ns.draw(at: CGPoint(x: right ? p.x - size.width : p.x, y: p.y - size.height), withAttributes: attrs)
        }
        text(current.label, font: UIFont(name: "ZenMaruGothic-Bold", size: 64), color: .white, at: CGPoint(x: 42, y: 120))
        text(current.stamp, font: UIFont(name: "DotGothic16-Regular", size: 48), color: UIColor(hex: 0xFF8A1F),
             at: CGPoint(x: s - 42, y: s - 36), right: true)
        if !current.memo.isEmpty {
            text(current.memo, font: UIFont(name: "ZenMaruGothic-Medium", size: 38), color: .white,
                 at: CGPoint(x: 42, y: s - (watermark ? 96 : 40)))
        }
        if watermark {
            text("つきいちアルバム", font: UIFont(name: "ZenMaruGothic-Bold", size: 32),
                 color: UIColor.white.withAlphaComponent(0.85), at: CGPoint(x: 42, y: s - 40))
        }
    }
}
