import Foundation

/// Um preset guarda a *intenção* do efeito, não só valores rígidos.
/// Na captura, o CameraController traduz a intenção para os limites
/// reais da lente ativa (clamp de ISO/obturador ao formato ativo).
struct CameraPreset: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String                 // nome amigável: "Noite na Paulista"
    var isFavorite: Bool = false
    var isBuiltIn: Bool = false

    var lens: LensPreference = .main
    var exposure: ExposureIntent = .auto(evCompensation: 0)
    var maxISO: Float = 1600         // teto de ruído aceitável
    var whiteBalance: WhiteBalanceIntent = .auto
    var focus: FocusIntent = .continuousAuto
    var capture: CaptureIntent = .single
    var hint: String?                // dica contextual exibida na tela
}

enum LensPreference: String, Codable, CaseIterable {
    case ultraWide, main, telephoto, front

    var label: String {
        switch self {
        case .ultraWide: return "0,5x"
        case .main: return "1x"
        case .telephoto: return "2x+"
        case .front: return "Frontal"
        }
    }
}

enum ExposureIntent: Codable, Equatable {
    /// Automática com compensação (presets de luz do dia).
    case auto(evCompensation: Float)
    /// Obturador-alvo; o ISO é calculado pela fotometria e limitado
    /// por `maxISO`. É o coração dos presets adaptativos de movimento.
    case shutterPriority(seconds: Double)
    /// Totalmente manual (preset "fixo" salvo pelo usuário).
    case manual(seconds: Double, iso: Float)

    var isManualLike: Bool {
        switch self {
        case .auto: return false
        case .shutterPriority, .manual: return true
        }
    }
}

enum WhiteBalanceIntent: Codable, Equatable {
    case auto
    case locked(temperatureKelvin: Float, tint: Float)
}

enum FocusIntent: String, Codable {
    case continuousAuto, locked, manual
}

enum CaptureIntent: Codable, Equatable {
    case single
    /// Empilhamento de quadros (rastros de luz). Fase 3 do blueprint;
    /// na prova de conceito captura uma foto única longa.
    case stack(durationSeconds: Double, blend: BlendMode)
}

enum BlendMode: String, Codable {
    case lighten
    case average
}

extension CameraPreset {
    static let builtIns: [CameraPreset] = [
        .init(name: "Dia de sol", isBuiltIn: true,
              exposure: .auto(evCompensation: -0.7), maxISO: 200,
              hint: "Compensação negativa protege céu e áreas claras."),
        .init(name: "Sombra e interior", isBuiltIn: true,
              exposure: .auto(evCompensation: 0.3), maxISO: 1600,
              hint: "Um toque de luz a mais, sem forçar o ISO."),
        .init(name: "Congelar movimento", isBuiltIn: true,
              exposure: .shutterPriority(seconds: 1.0 / 1000), maxISO: 3200,
              hint: "Em pouca luz o ISO sobe e o ruído aparece."),
        .init(name: "Veículos borrados", isBuiltIn: true,
              exposure: .shutterPriority(seconds: 1.0 / 15), maxISO: 400,
              hint: "Apoie o iPhone; de dia pode estourar sem filtro ND."),
        .init(name: "Panning", isBuiltIn: true,
              exposure: .shutterPriority(seconds: 1.0 / 30), maxISO: 400,
              hint: "Acompanhe o veículo com a câmera durante o clique."),
        .init(name: "Rastros da cidade", isBuiltIn: true,
              exposure: .shutterPriority(seconds: 1.0 / 30), maxISO: 800,
              capture: .stack(durationSeconds: 4, blend: .lighten),
              hint: "Tripé ou apoio firme. Empilhamento de quadros entra na fase 3; por ora, foto única."),
        .init(name: "Retrato com desfoque", isBuiltIn: true, lens: .telephoto,
              exposure: .auto(evCompensation: 0), maxISO: 800,
              hint: "Aproxime-se do assunto e afaste-o do fundo."),
    ]
}

/// Ajustes correntes da tela (o que os sliders mexem e o que
/// "Salvar como preset" grava).
struct CameraSettings: Equatable {
    var lens: LensPreference = .main
    var evCompensation: Float = 0
    var shutterSeconds: Double = 1.0 / 125
    var iso: Float = 200
    var maxISO: Float = 1600
    var manualExposure: Bool = false
    var lockWhiteBalance: Bool = false
    var whiteBalanceKelvin: Float = 5500

    var shutterLabel: String {
        if shutterSeconds >= 1 { return String(format: "%.0fs", shutterSeconds) }
        let denominator = Int((1.0 / shutterSeconds).rounded())
        return "1/\(denominator)"
    }
}
