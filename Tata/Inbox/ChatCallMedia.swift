import AVFoundation
import SwiftUI

// All capture graph changes and blocking start/stop calls run on the same queue.
final class ChatCamera: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Tata.ChatCamera")

    private weak var layer: AVCaptureVideoPreviewLayer?

    func attach(_ layer: AVCaptureVideoPreviewLayer) {
        queue.async { [self] in
            self.layer = layer
            layer.session = session
            orientLayer()
        }
    }

    func detach(_ layer: AVCaptureVideoPreviewLayer) {
        queue.async { [self] in
            layer.session = nil
            if self.layer === layer { self.layer = nil }
        }
    }

    private func orientLayer() {
        guard let connection = layer?.connection,
              let input = session.inputs.first as? AVCaptureDeviceInput else { return }
        if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = input.device.position == .front
        }
    }

    static func device(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    func start(_ position: AVCaptureDevice.Position) async -> Bool {
        await withCheckedContinuation { result in
            queue.async { [self] in
                guard let device = Self.device(position), let input = try? AVCaptureDeviceInput(device: device) else {
                    result.resume(returning: false)
                    return
                }
                session.beginConfiguration()
                session.automaticallyConfiguresApplicationAudioSession = false
                if session.canSetSessionPreset(.medium) { session.sessionPreset = .medium }
                let old = session.inputs
                old.forEach { session.removeInput($0) }
                let accepted = session.canAddInput(input)
                if accepted { session.addInput(input) }
                else { old.filter { session.canAddInput($0) }.forEach { session.addInput($0) } }
                session.commitConfiguration()
                orientLayer()
                if accepted && !session.isRunning { session.startRunning() }
                result.resume(returning: accepted && session.isRunning)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
            guard !session.inputs.isEmpty else { return }
            session.beginConfiguration()
            session.inputs.forEach { session.removeInput($0) }
            session.commitConfiguration()
        }
    }
}

@MainActor
final class ChatCallMedia: ObservableObject {
    enum MediaIssue: String, Identifiable {
        case cameraDenied = "Allow camera access in Settings to preview your camera."
        case cameraRestricted = "Camera access is restricted on this device."
        case microphoneDenied = "Allow microphone access in Settings to preview your input level."
        case microphoneRestricted = "Microphone access is restricted on this device."
        case unavailable = "No camera is available on this device."
        case startFailed = "The camera could not start. Try again."

        var id: Self { self }
    }

    let camera = ChatCamera()
    @Published var issue: MediaIssue?
    @Published private(set) var cameraOn = false
    @Published private(set) var front = true
    @Published private(set) var cameraBusy = false
    @Published private(set) var micOn = false
    @Published private(set) var micBusy = false
    @Published private(set) var speaker = false
    @Published private(set) var level: Float = 0
    private var cameraRequest = UUID()
    private var audioRequest = UUID()
    private var engine: AVAudioEngine?
    private var previousAudio: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    var canFlip: Bool { cameraOn && ChatCamera.device(front ? .back : .front) != nil }

    private func permissionIssue(for type: AVMediaType) async -> MediaIssue? {
        var status = AVCaptureDevice.authorizationStatus(for: type)
        if status == .notDetermined {
            if await AVCaptureDevice.requestAccess(for: type) { return nil }
            status = AVCaptureDevice.authorizationStatus(for: type)
        }
        if status == .authorized { return nil }
        if status == .restricted { return type == .video ? .cameraRestricted : .microphoneRestricted }
        return type == .video ? .cameraDenied : .microphoneDenied
    }

    func startCamera(flip: Bool = false) async {
        guard !cameraBusy else { return }
        let id = UUID()
        cameraRequest = id
        cameraBusy = true
        defer { if id == cameraRequest { cameraBusy = false } }
        let permission = await permissionIssue(for: .video)
        guard cameraRequest == id, !Task.isCancelled else { return }
        if let permission {
            issue = permission
            return
        }
        let position: AVCaptureDevice.Position = flip ? (front ? .back : .front) : (ChatCamera.device(.front) != nil ? .front : .back)
        guard ChatCamera.device(position) != nil else {
            issue = .unavailable
            return
        }
        let success = await camera.start(position)
        guard cameraRequest == id else { return }
        if success {
            front = position == .front
            cameraOn = true
        } else {
            stopCamera()
            issue = .startFailed
        }
    }

    func stopCamera() {
        cameraRequest = UUID()
        cameraBusy = false
        cameraOn = false
        camera.stop()
    }

    func toggleMicrophone() async {
        if micOn { stopAudio(); return }
        guard !micBusy else { return }
        let id = UUID()
        audioRequest = id
        micBusy = true
        defer { if id == audioRequest { micBusy = false } }
        let permission = await permissionIssue(for: .audio)
        guard audioRequest == id, !Task.isCancelled else { return }
        if let permission {
            issue = permission
            return
        }
        let audio = AVAudioSession.sharedInstance()
        do {
            previousAudio = (audio.category, audio.mode, audio.categoryOptions)
            try audio.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
            try audio.setActive(true)
            let newEngine = AVAudioEngine()
            let input = newEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else { throw Notice("Microphone unavailable.") }
            input.installTap(onBus: 0, bufferSize: 2048, format: format, block: Self.levelTap { [weak self] sample in
                Task { @MainActor in
                    guard let self, self.audioRequest == id, self.micOn else { return }
                    self.level = sample
                }
            })
            engine = newEngine
            try newEngine.start()
            micOn = true
            refreshRoute()
        } catch {
            stopAudio()
            Alerts.show("The microphone could not start. Check the audio input and try again.")
        }
    }

    nonisolated private static func levelTap(_ sample: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var energy: Float = 0
            for i in 0..<Int(buffer.frameLength) { energy += channel[i] * channel[i] }
            sample(min(1, sqrt(energy / Float(buffer.frameLength)) * 5))
        }
    }

    func refreshRoute() {
        speaker = micOn && AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
    }

    func toggleSpeaker() {
        guard micOn else { return }
        do {
            try AVAudioSession.sharedInstance().overrideOutputAudioPort(speaker ? .none : .speaker)
            refreshRoute()
        } catch { Alerts.show("The audio output could not be changed.") }
    }

    func stopAudio() {
        audioRequest = UUID()
        micBusy = false
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        if let previousAudio {
            let audio = AVAudioSession.sharedInstance()
            try? audio.setActive(false, options: .notifyOthersOnDeactivation)
            try? audio.setCategory(previousAudio.0, mode: previousAudio.1, options: previousAudio.2)
            self.previousAudio = nil
        }
        micOn = false
        speaker = false
        level = 0
    }

    func stop() { stopCamera(); stopAudio() }
}
