import AVFoundation
import Photos
import SwiftUI
import UIKit

/// Controla a sessão de captura e traduz presets (intenção) para os
/// parâmetros reais da lente ativa, sempre limitados ao hardware.
@MainActor
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var permissionDenied = false
    @Published var isRunning = false
    @Published var availableLenses: [LensPreference] = [.main]
    @Published var settings = CameraSettings()
    @Published var activePresetName = "Dia de sol"
    @Published var isModified = false
    @Published var hint: String?
    @Published var warning: String?
    @Published var lastThumbnail: UIImage?
    @Published var readoutISO: Float = 0
    @Published var readoutShutter: Double = 0
    @Published var statusMessage: String?

    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var input: AVCaptureDeviceInput?
    private var readoutTimer: Timer?
    private var manualLikeCapture = false

    // MARK: - Ciclo de vida

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    if granted { self?.configureAndRun() }
                    else { self?.permissionDenied = true }
                }
            }
        default:
            permissionDenied = true
        }
    }

    func stop() {
        readoutTimer?.invalidate()
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
        isRunning = false
    }

    private func configureAndRun() {
        discoverLenses()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                self.setupSession(lens: self.settings.lens)
                self.apply(preset: CameraPreset.builtIns[0])
            }
        }
        readoutTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateReadout() }
        }
    }

    private func discoverLenses() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera,
                          .builtInTelephotoCamera, .builtInTrueDepthCamera],
            mediaType: .video, position: .unspecified)
        var lenses: [LensPreference] = []
        for device in discovery.devices {
            switch (device.deviceType, device.position) {
            case (.builtInUltraWideCamera, .back): lenses.append(.ultraWide)
            case (.builtInWideAngleCamera, .back): lenses.append(.main)
            case (.builtInTelephotoCamera, .back): lenses.append(.telephoto)
            case (_, .front): lenses.append(.front)
            default: break
            }
        }
        let unique = LensPreference.allCases.filter { lenses.contains($0) }
        availableLenses = unique.isEmpty ? [.main] : unique
        if !availableLenses.contains(settings.lens) { settings.lens = .main }
    }

    private func device(for lens: LensPreference) -> AVCaptureDevice? {
        switch lens {
        case .ultraWide:
            return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .main:
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .telephoto:
            return AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .front:
            return AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
    }

    private func setupSession(lens: LensPreference) {
        guard let newDevice = device(for: lens),
              let newInput = try? AVCaptureDeviceInput(device: newDevice) else {
            statusMessage = "Não consegui abrir esta lente."
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let oldInput = input { session.removeInput(oldInput) }
        if session.canAddInput(newInput) {
            session.addInput(newInput)
            input = newInput
            device = newDevice
        }
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        session.commitConfiguration()

        if let connection = photoOutput.connection(with: .video),
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        sessionQueue.async { [session] in
            if !session.isRunning { session.startRunning() }
        }
        isRunning = true
    }

    // MARK: - Presets e ajustes

    func apply(preset: CameraPreset) {
        activePresetName = preset.name
        isModified = false
        hint = preset.hint
        manualLikeCapture = preset.exposure.isManualLike

        let targetLens = availableLenses.contains(preset.lens) ? preset.lens : .main
        if targetLens != settings.lens || device == nil {
            settings.lens = targetLens
            setupSession(lens: targetLens)
        }

        settings.maxISO = preset.maxISO
        switch preset.whiteBalance {
        case .auto:
            settings.lockWhiteBalance = false
        case .locked(let kelvin, _):
            settings.lockWhiteBalance = true
            settings.whiteBalanceKelvin = kelvin
        }

        switch preset.exposure {
        case .auto(let ev):
            settings.manualExposure = false
            settings.evCompensation = ev
            applyAutoExposure(ev: ev)
        case .shutterPriority(let seconds):
            settings.manualExposure = true
            settings.shutterSeconds = seconds
            settings.iso = estimatedISO(forShutter: seconds, maxISO: preset.maxISO)
            applyManualExposure(seconds: seconds, iso: settings.iso)
        case .manual(let seconds, let iso):
            settings.manualExposure = true
            settings.shutterSeconds = seconds
            settings.iso = iso
            applyManualExposure(seconds: seconds, iso: iso)
        }
        applyWhiteBalance()
        applyFocus(preset.focus)
        updateWarning(for: preset)
        updateReadout()
    }

    /// Reaplica os ajustes correntes depois que um slider mexeu.
    func applySettings(markModified: Bool = true) {
        if markModified { isModified = true }
        manualLikeCapture = settings.manualExposure
        if settings.manualExposure {
            applyManualExposure(seconds: settings.shutterSeconds, iso: settings.iso)
        } else {
            applyAutoExposure(ev: settings.evCompensation)
        }
        applyWhiteBalance()
        updateReadout()
    }

    func switchLens(_ lens: LensPreference) {
        guard availableLenses.contains(lens) else { return }
        settings.lens = lens
        isModified = true
        setupSession(lens: lens)
        applySettings(markModified: false)
    }

    func brighter(by delta: Float) {
        if settings.manualExposure {
            settings.iso = min(settings.maxISO, max(25, settings.iso * pow(2, delta)))
        } else {
            settings.evCompensation = min(2, max(-2, settings.evCompensation + delta))
        }
        applySettings()
    }

    func moreMotion(byStops stops: Double) {
        settings.manualExposure = true
        settings.shutterSeconds = min(1.0, max(1.0 / 4000, settings.shutterSeconds * pow(2, stops)))
        settings.iso = estimatedISO(forShutter: settings.shutterSeconds, maxISO: settings.maxISO)
        applySettings()
    }

    /// ISO que mantém o brilho atual com o novo obturador, corrigido
    /// pelo desvio de fotometria e limitado ao hardware e ao teto do preset.
    private func estimatedISO(forShutter seconds: Double, maxISO: Float) -> Float {
        guard let device else { return min(maxISO, 400) }
        let currentDuration = CMTimeGetSeconds(device.exposureDuration)
        guard currentDuration > 0, seconds > 0 else { return min(maxISO, device.iso) }
        let offset = device.exposureTargetOffset
        var iso = device.iso * Float(currentDuration / seconds) * pow(2, -offset)
        iso = min(iso, maxISO)
        iso = min(max(iso, device.activeFormat.minISO), device.activeFormat.maxISO)
        return iso
    }

    private func applyAutoExposure(ev: Float) {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            let bias = min(max(ev, device.minExposureTargetBias), device.maxExposureTargetBias)
            device.setExposureTargetBias(bias, completionHandler: nil)
        } catch {
            statusMessage = "Não consegui ajustar a exposição."
        }
    }

    private func applyManualExposure(seconds: Double, iso: Float) {
        guard let device, device.isExposureModeSupported(.custom) else { return }
        let format = device.activeFormat
        let clampedSeconds = min(max(seconds, CMTimeGetSeconds(format.minExposureDuration)),
                                 CMTimeGetSeconds(format.maxExposureDuration))
        let clampedISO = min(max(iso, format.minISO), format.maxISO)
        settings.shutterSeconds = clampedSeconds
        settings.iso = clampedISO
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            device.setExposureModeCustom(
                duration: CMTimeMakeWithSeconds(clampedSeconds, preferredTimescale: 1_000_000),
                iso: clampedISO, completionHandler: nil)
        } catch {
            statusMessage = "Não consegui travar obturador/ISO."
        }
    }

    private func applyWhiteBalance() {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if settings.lockWhiteBalance, device.isWhiteBalanceModeSupported(.locked) {
                let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                    temperature: settings.whiteBalanceKelvin, tint: 0)
                var gains = device.deviceWhiteBalanceGains(for: values)
                let maxGain = device.maxWhiteBalanceGain
                gains.redGain = min(max(gains.redGain, 1), maxGain)
                gains.greenGain = min(max(gains.greenGain, 1), maxGain)
                gains.blueGain = min(max(gains.blueGain, 1), maxGain)
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
            } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        } catch { /* WB é refinamento; não bloqueia a foto */ }
    }

    private func applyFocus(_ focus: FocusIntent) {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            switch focus {
            case .continuousAuto:
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
            case .locked, .manual:
                if device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                }
            }
        } catch { /* idem */ }
    }

    func focus(at point: CGPoint) {
        guard let device else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
            }
        } catch { /* idem */ }
    }

    private func updateWarning(for preset: CameraPreset) {
        warning = nil
        if case .shutterPriority(let seconds) = preset.exposure, seconds >= 1.0 / 30,
           let device, device.iso <= device.activeFormat.minISO + 1, seconds > 1.0 / 60 {
            warning = "Luz demais para este efeito: pode estourar. Reduza o tempo ou use filtro ND."
        }
        if settings.iso >= 1600 {
            warning = "ISO alto: espere ruído. Mais luz ajuda mais que mais ISO."
        }
    }

    private func updateReadout() {
        guard let device else { return }
        readoutISO = device.iso
        readoutShutter = CMTimeGetSeconds(device.exposureDuration)
    }

    var readoutShutterLabel: String {
        guard readoutShutter > 0 else { return "—" }
        if readoutShutter >= 1 { return String(format: "%.1fs", readoutShutter) }
        return "1/\(Int((1.0 / readoutShutter).rounded()))"
    }

    // MARK: - Captura

    func capturePhoto() {
        let settings = AVCapturePhotoSettings()
        // Sem .speed, o sistema pode sobrescrever ISO/obturador manuais
        // em cena escura para fundir imagens.
        settings.photoQualityPrioritization = manualLikeCapture ? .speed : .balanced
        if let connection = photoOutput.connection(with: .video),
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    fileprivate func handleCapturedPhoto(data: Data?) {
        guard let data, let image = UIImage(data: data) else {
            statusMessage = "A captura falhou. Tente de novo."
            return
        }
        lastThumbnail = image
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    self?.statusMessage = "Sem permissão para salvar no Fotos."
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
            } completionHandler: { success, _ in
                Task { @MainActor in
                    self?.statusMessage = success ? "Foto salva no Fotos." : "Não consegui salvar no Fotos."
                }
            }
        }
    }

    /// Converte os ajustes correntes num preset pessoal salvável.
    func makePreset(named name: String) -> CameraPreset {
        CameraPreset(
            name: name,
            lens: settings.lens,
            exposure: settings.manualExposure
                ? .manual(seconds: settings.shutterSeconds, iso: settings.iso)
                : .auto(evCompensation: settings.evCompensation),
            maxISO: settings.maxISO,
            whiteBalance: settings.lockWhiteBalance
                ? .locked(temperatureKelvin: settings.whiteBalanceKelvin, tint: 0)
                : .auto,
            hint: "Preset pessoal salvo em \(Date().formatted(date: .abbreviated, time: .shortened)).")
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput,
                                 didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        Task { @MainActor in self.handleCapturedPhoto(data: data) }
    }
}

// MARK: - Preview

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onTap: (CGPoint) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if let connection = uiView.previewLayer.connection,
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap) }

    final class Coordinator: NSObject {
        let onTap: (CGPoint) -> Void
        init(onTap: @escaping (CGPoint) -> Void) { self.onTap = onTap }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PreviewView else { return }
            let point = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: point)
            onTap(devicePoint)
        }
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
