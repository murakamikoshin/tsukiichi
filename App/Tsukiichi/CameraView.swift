import AVFoundation
import SwiftUI
import UIKit

/// カメラ本体。正方形のプレビューに映っている範囲を、そのまま正方形の1枚にする。
final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    enum State { case starting, ready, denied, unavailable }

    @Published var state: State = .starting
    @Published var front = false

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera.session")
    private var onShot: ((UIImage?) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                if ok { self.configure() } else { DispatchQueue.main.async { self.state = .denied } }
            }
        default:
            state = .denied
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    private func configure() {
        let useFront = front
        queue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            for input in self.session.inputs { self.session.removeInput(input) }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: useFront ? .front : .back),
                  let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                DispatchQueue.main.async { self.state = .unavailable }
                return
            }
            self.session.addInput(input)
            if !self.session.outputs.contains(self.output), self.session.canAddOutput(self.output) {
                self.session.addOutput(self.output)
            }
            self.session.commitConfiguration()
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { self.state = .ready }
        }
    }

    func flip() {
        front.toggle()
        configure()
    }

    func shoot(_ done: @escaping (UIImage?) -> Void) {
        onShot = done
        let mirrored = front
        queue.async {
            if let conn = self.output.connection(with: .video) {
                // アプリは縦向き固定。センサーは横向きなので 90 度回して縦の写真にする
                if conn.isVideoRotationAngleSupported(90) { conn.videoRotationAngle = 90 }
                if conn.isVideoMirroringSupported {
                    conn.automaticallyAdjustsVideoMirroring = false
                    conn.isVideoMirrored = mirrored
                }
            }
            self.output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        var result: UIImage?
        if error == nil, let data = photo.fileDataRepresentation(), let img = UIImage(data: data) {
            result = img.upright().centerSquare(side: Store.photoSide)
        }
        DispatchQueue.main.async {
            self.onShot?(result)
            self.onShot = nil
        }
    }
}

/// カメラの映像を出す面
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

/// 撮影の画面。前回の写真を薄く重ねて、同じ構図で撮れるようにする。写真に集中できるよう、暗い画面
struct CameraScreen: View {
    let title: String
    let ghost: UIImage?
    let ghostLabel: String?
    let onDone: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var cam = CameraModel()
    @State private var opacity = 0.4
    @State private var taken: UIImage?
    @State private var shooting = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 16) {
            DarkHeader(title: title)
            stage
            VStack(alignment: .leading, spacing: 16) {
                if let taken {
                    HStack(spacing: 8) {
                        Button("撮り直す") { self.taken = nil }
                            .buttonStyle(AppButton())
                        Button("この写真を使う") {
                            onDone(taken)
                            dismiss()
                        }
                        .buttonStyle(AppButton(kind: .fill))
                    }
                } else if cam.state == .ready {
                    if let ghostLabel {
                        Text("薄く見えているのが\(ghostLabel)の写真です。同じ構図になるように合わせます。")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                        HStack(spacing: 12) {
                            Text("前回を重ねる").font(.subheadline).foregroundStyle(Theme.mute)
                            Slider(value: $opacity, in: 0...0.8)
                        }
                    }
                    HStack(spacing: 8) {
                        Button("やめる") { dismiss() }
                            .buttonStyle(AppButton())
                        Button { cam.flip() } label: { Label("切り替え", systemImage: "arrow.triangle.2.circlepath.camera") }
                            .buttonStyle(AppButton())
                        Button {
                            shooting = true
                            failed = false
                            cam.shoot { img in
                                shooting = false
                                if let img { taken = img } else { failed = true }
                            }
                        } label: { Label("撮る", systemImage: "camera") }
                            .buttonStyle(AppButton(kind: .fill))
                            .disabled(shooting)
                    }
                    if failed {
                        Text("撮影できませんでした。もう一度試してください。").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.bad)
                    }
                } else {
                    Button("閉じる") { dismiss() }.buttonStyle(AppButton())
                }
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .background(Color.black.ignoresSafeArea())
        .tint(Theme.ink)
        .onAppear { cam.start() }
        .onDisappear { cam.stop() }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var stage: some View {
        ZStack {
            Color.black
            switch cam.state {
            case .ready, .starting:
                if let taken {
                    Image(uiImage: taken).resizable().scaledToFill()
                } else {
                    CameraPreview(session: cam.session)
                    if let ghost {
                        Image(uiImage: ghost).resizable().scaledToFill().opacity(opacity).allowsHitTesting(false)
                    }
                }
            case .denied:
                notice("カメラが許可されていません", "設定アプリでカメラを許可すると、ここで撮影できます。", button: "設定を開く") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            case .unavailable:
                notice("この端末ではカメラを使えません", "アルバムの画面に戻って「写真から選ぶ」を使ってください。", button: nil) {}
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipped()
    }

    private func notice(_ title: String, _ body: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera").font(.largeTitle).foregroundStyle(Theme.mute)
            Text(title).font(.headline)
            Text(body).font(.subheadline).foregroundStyle(Theme.mute).multilineTextAlignment(.center)
            if let button {
                Button(button, action: action).buttonStyle(AppButton(kind: .fill, wide: false))
            }
        }
        .padding(24)
    }
}
