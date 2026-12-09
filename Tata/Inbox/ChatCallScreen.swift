import AVFoundation
import SwiftUI

enum ChatCallMode: String, Identifiable {
    case voice = "Voice preview"
    case video = "Video preview"
    var id: Self { self }
}

private final class ChatCameraSurface: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var cameraLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private struct ChatCameraView: UIViewRepresentable {
    let camera: ChatCamera

    func makeCoordinator() -> ChatCamera { camera }

    func makeUIView(context: Context) -> ChatCameraSurface {
        let view = ChatCameraSurface()
        view.cameraLayer.videoGravity = .resizeAspectFill
        camera.attach(view.cameraLayer)
        return view
    }

    func updateUIView(_ view: ChatCameraSurface, context: Context) {}

    static func dismantleUIView(_ view: ChatCameraSurface, coordinator: ChatCamera) {
        coordinator.detach(view.cameraLayer)
    }
}

struct ChatCallScreen: View {
    let mode: ChatCallMode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @StateObject private var media = ChatCallMedia()

    private var video: Bool { mode == .video }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0x172143), Color(rgb: 0x273665), Paint.film],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            if video {
                ChatCameraView(camera: media.camera)
                    .ignoresSafeArea().opacity(media.cameraOn ? 1 : 0).accessibilityHidden(true)
            }
            if media.cameraOn {
                LinearGradient(colors: [.black.opacity(0.46), .clear, .black.opacity(0.65)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            VStack(spacing: 12) {
                HStack {
                    Label(mode.rawValue, systemImage: video ? "video.fill" : "mic.fill")
                        .font(.label(16))
                    Spacer()
                    if media.cameraOn {
                        Text("Your camera").font(.label(13))
                    }
                }
                GeometryReader { space in
                    let targetCenterY = space.size.height / 2
                    VStack(spacing: 12) {
                        if !media.cameraOn {
                            Image(systemName: video ? "video.slash" : "mic")
                                .font(.system(size: 40)).frame(width: 90, height: 90)
                                .background(.white.opacity(0.14), in: Circle()).accessibilityHidden(true)
                        }
                        Text("Only on this iPhone").font(.label(17))
                        if media.micOn {
                            ProgressView(value: Double(media.level)).tint(.white)
                                .frame(width: 86).accessibilityLabel("Microphone level")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .visualEffect { content, geometry in
                        content.offset(y: max(0, targetCenterY - geometry.size.height / 2))
                    }
                }
                HStack(spacing: 0) {
                    HStack(spacing: 6) {
                        if video {
                            control("Switch camera", icon: "camera.rotate", style: .compact) {
                                Task { await media.startCamera(flip: true) }
                            }
                            .disabled(!media.canFlip || media.cameraBusy)
                        }
                        control(media.speaker ? "Turn speaker off" : "Turn speaker on",
                                icon: media.speaker ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                action: media.toggleSpeaker)
                        .disabled(!media.micOn)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: video ? .center : .leading)
                    control("Close preview", icon: "xmark", style: .close) {
                        media.stop()
                        dismiss()
                    }
                    HStack(spacing: 6) {
                        control(media.micOn ? "Mute microphone" : "Enable microphone",
                                icon: media.micOn ? "mic.fill" : "mic.slash.fill") {
                            Task { await media.toggleMicrophone() }
                        }
                        .disabled(media.micBusy)
                        if video {
                            control(media.cameraOn ? "Turn camera off" : "Turn camera on",
                                    icon: media.cameraOn ? "video.fill" : "video.slash.fill", style: .compact) {
                                if media.cameraOn { media.stopCamera() }
                                else { Task { await media.startCamera() } }
                            }
                            .disabled(media.cameraBusy)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: video ? .center : .trailing)
                }
                .frame(maxWidth: video ? 360 : 214)
            }.padding(24)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .alert(item: $media.issue) { issue in
            let title = Text(issue.rawValue)
            if issue == .cameraDenied || issue == .microphoneDenied {
                return Alert(title: title, primaryButton: .default(Text("Open Settings"), action: settings),
                             secondaryButton: .cancel())
            }
            return Alert(title: title, dismissButton: .default(Text("OK")))
        }
        .onDisappear { media.stop() }
        .onChange(of: phase) { _, next in if next == .background { media.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification, object: media.camera.session)) { _ in
            media.stopCamera()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification, object: media.camera.session)) { _ in
            media.stopCamera()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               type == AVAudioSession.InterruptionType.began.rawValue { media.stopAudio() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in media.refreshRoute() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in media.stop() }
    }

    private func settings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private enum ControlStyle { case standard, compact, close }

    private func control(_ title: String, icon: String, style: ControlStyle = .standard, action: @escaping () -> Void) -> some View {
        let size: CGFloat
        switch style {
        case .standard: size = video ? 48 : 52
        case .compact: size = 40
        case .close: size = video ? 56 : 62
        }
        return Button(action: action) {
            Image(systemName: icon)
                .font((style == .compact ? Font.body : .title3).weight(.semibold))
                .frame(width: size, height: size)
                .background(style == .close ? Paint.red : Color.black.opacity(0.36), in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.borderless).accessibilityLabel(title)
    }
}
