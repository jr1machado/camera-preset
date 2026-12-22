import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var camera = CameraController()
    @StateObject private var store = PresetStore()

    @State private var showingAdjustments = false
    @State private var showingSaveAlert = false
    @State private var newPresetName = ""
    @State private var renamingPreset: CameraPreset?
    @State private var renameText = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 10) {
                readoutBar
                preview
                hintArea
                presetStrip
                quickControls
                bottomBar
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if camera.permissionDenied {
                permissionOverlay
            }
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .sheet(isPresented: $showingAdjustments) {
            adjustmentsSheet
                .presentationDetents([.medium, .large])
        }
        .alert("Salvar como preset", isPresented: $showingSaveAlert) {
            TextField("Nome amigável, ex.: Noite na Paulista", text: $newPresetName)
            Button("Cancelar", role: .cancel) { newPresetName = "" }
            Button("Salvar") {
                let name = newPresetName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let preset = camera.makePreset(named: name)
                store.add(preset)
                camera.apply(preset: preset)
                newPresetName = ""
            }
        } message: {
            Text("Guarda lente, exposição, ISO e balanço de branco atuais com esse nome.")
        }
        .alert("Renomear preset", isPresented: Binding(
            get: { renamingPreset != nil },
            set: { if !$0 { renamingPreset = nil } })) {
            TextField("Novo nome", text: $renameText)
            Button("Cancelar", role: .cancel) { renamingPreset = nil }
            Button("Salvar") {
                if let preset = renamingPreset {
                    store.rename(preset, to: renameText)
                }
                renamingPreset = nil
            }
        }
    }

    // MARK: - Peças da tela

    private var readoutBar: some View {
        HStack(spacing: 14) {
            Label(camera.settings.lens.label, systemImage: "camera.aperture")
            Text(camera.readoutShutterLabel)
            Text("ISO \(Int(camera.readoutISO))")
            Text(String(format: "EV %+.1f", camera.settings.evCompensation))
            Spacer()
            Text(camera.activePresetName + (camera.isModified ? " • modificado" : ""))
                .lineLimit(1)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.white.opacity(0.9))
    }

    private var preview: some View {
        CameraPreview(session: camera.session) { devicePoint in
            camera.focus(at: devicePoint)
            camera.statusMessage = "Foco e exposição no ponto tocado."
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .bottomLeading) {
            if let message = camera.statusMessage {
                Text(message)
                    .font(.caption)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(10)
            }
        }
    }

    @ViewBuilder
    private var hintArea: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let warning = camera.warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
            }
            if let hint = camera.hint {
                Text(hint).foregroundStyle(.white.opacity(0.75))
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 34, alignment: .topLeading)
    }

    private var presetStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.allPresets) { preset in
                    Button {
                        camera.apply(preset: preset)
                    } label: {
                        HStack(spacing: 4) {
                            if preset.isFavorite {
                                Image(systemName: "star.fill").font(.caption2)
                            }
                            Text(preset.name).font(.subheadline.weight(.medium))
                        }
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(
                            preset.name == camera.activePresetName && !camera.isModified
                                ? Color.yellow : Color.white.opacity(0.14),
                            in: Capsule())
                        .foregroundStyle(
                            preset.name == camera.activePresetName && !camera.isModified
                                ? Color.black : Color.white)
                    }
                    .contextMenu {
                        if !preset.isBuiltIn {
                            Button(preset.isFavorite ? "Desfavoritar" : "Favoritar",
                                   systemImage: "star") { store.toggleFavorite(preset) }
                            Button("Duplicar", systemImage: "plus.square.on.square") {
                                store.duplicate(preset)
                            }
                            Button("Renomear", systemImage: "pencil") {
                                renameText = preset.name
                                renamingPreset = preset
                            }
                            Button("Excluir", systemImage: "trash", role: .destructive) {
                                store.delete(preset)
                            }
                        } else {
                            Button("Duplicar para meus presets",
                                   systemImage: "plus.square.on.square") {
                                store.duplicate(preset)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var quickControls: some View {
        HStack(spacing: 8) {
            quickButton("Mais escuro", icon: "minus.circle") { camera.brighter(by: -0.3) }
            quickButton("Mais claro", icon: "plus.circle") { camera.brighter(by: 0.3) }
            quickButton("Menos movimento", icon: "hare") { camera.moreMotion(byStops: -1) }
            quickButton("Mais movimento", icon: "tortoise") { camera.moreMotion(byStops: 1) }
        }
    }

    private func quickButton(_ title: String, icon: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(.white)
        }
    }

    private var bottomBar: some View {
        HStack {
            Group {
                if let thumbnail = camera.lastThumbnail {
                    Image(uiImage: thumbnail)
                        .resizable().scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 48, height: 48)
                        .overlay(Image(systemName: "photo").foregroundStyle(.white.opacity(0.6)))
                }
            }
            .frame(width: 76, alignment: .leading)

            Spacer()

            Button {
                camera.capturePhoto()
            } label: {
                ZStack {
                    Circle().stroke(Color.white, lineWidth: 4).frame(width: 74, height: 74)
                    Circle().fill(Color.white).frame(width: 62, height: 62)
                }
            }
            .accessibilityLabel("Fotografar")

            Spacer()

            VStack(spacing: 8) {
                Button {
                    showingAdjustments = true
                } label: {
                    Label("Ajustes", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                }
                Button {
                    showingSaveAlert = true
                } label: {
                    Label("Salvar preset", systemImage: "bookmark")
                        .font(.caption.weight(.semibold))
                }
            }
            .foregroundStyle(.yellow)
            .frame(width: 76, alignment: .trailing)
        }
    }

    private var permissionOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill").font(.largeTitle)
            Text("Preciso da câmera para fotografar com seus presets.")
                .multilineTextAlignment(.center)
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(28)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 20))
        .foregroundStyle(.white)
        .padding(24)
    }

    // MARK: - Ajustes finos

    private var adjustmentsSheet: some View {
        NavigationStack {
            Form {
                Section("Lente") {
                    Picker("Lente", selection: Binding(
                        get: { camera.settings.lens },
                        set: { camera.switchLens($0) })) {
                        ForEach(camera.availableLenses, id: \.self) { lens in
                            Text(lens.label).tag(lens)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Exposição") {
                    Toggle("Manual (obturador + ISO)", isOn: $camera.settings.manualExposure)
                        .onChange(of: camera.settings.manualExposure) { _, _ in
                            camera.applySettings()
                        }
                    if camera.settings.manualExposure {
                        LabeledContent("Obturador", value: camera.settings.shutterLabel)
                        Slider(value: Binding(
                            get: { log2(camera.settings.shutterSeconds) },
                            set: { camera.settings.shutterSeconds = pow(2, $0) }),
                               in: -11...0, step: 1)
                            .onChange(of: camera.settings.shutterSeconds) { _, _ in
                                camera.applySettings()
                            }
                        LabeledContent("ISO", value: "\(Int(camera.settings.iso))")
                        Slider(value: Binding(
                            get: { Double(camera.settings.iso) },
                            set: { camera.settings.iso = Float($0) }),
                               in: 25...3200, step: 25)
                            .onChange(of: camera.settings.iso) { _, _ in
                                camera.applySettings()
                            }
                    } else {
                        LabeledContent("Compensação EV",
                                       value: String(format: "%+.1f", camera.settings.evCompensation))
                        Slider(value: $camera.settings.evCompensation, in: -2...2, step: 0.1)
                            .onChange(of: camera.settings.evCompensation) { _, _ in
                                camera.applySettings()
                            }
                    }
                    LabeledContent("Teto de ISO", value: "\(Int(camera.settings.maxISO))")
                    Slider(value: Binding(
                        get: { Double(camera.settings.maxISO) },
                        set: { camera.settings.maxISO = Float($0) }),
                           in: 100...6400, step: 100)
                }

                Section("Balanço de branco") {
                    Toggle("Travar temperatura", isOn: $camera.settings.lockWhiteBalance)
                        .onChange(of: camera.settings.lockWhiteBalance) { _, _ in
                            camera.applySettings()
                        }
                    if camera.settings.lockWhiteBalance {
                        LabeledContent("Temperatura",
                                       value: "\(Int(camera.settings.whiteBalanceKelvin)) K")
                        Slider(value: $camera.settings.whiteBalanceKelvin,
                               in: 2500...8000, step: 100)
                            .onChange(of: camera.settings.whiteBalanceKelvin) { _, _ in
                                camera.applySettings()
                            }
                    }
                }

                Section {
                    Button {
                        showingAdjustments = false
                        showingSaveAlert = true
                    } label: {
                        Label("Salvar ajustes como preset", systemImage: "bookmark")
                    }
                    if !store.userPresets.isEmpty {
                        ShareLink(item: exportJSON) {
                            Label("Exportar meus presets (JSON)",
                                  systemImage: "square.and.arrow.up")
                        }
                    }
                } footer: {
                    Text("Prova de conceito nativa: rastros por empilhamento e desfoque computacional entram nas próximas fases.")
                }
            }
            .navigationTitle("Ajustes")
            .toolbar {
                Button("Pronto") { showingAdjustments = false }
            }
        }
    }

    private var exportJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(store.userPresets),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }
}
