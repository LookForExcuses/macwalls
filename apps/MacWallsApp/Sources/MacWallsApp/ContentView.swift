import MacWallsCore
import SwiftUI

private enum StudioPalette {
    static let canvas = Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255)          // #0E1014
    static let rail = Color(red: 22 / 255, green: 25 / 255, blue: 32 / 255)            // #161920
    static let surface = Color(red: 29 / 255, green: 33 / 255, blue: 43 / 255)         // #1D212B
    static let textPrimary = Color(red: 243 / 255, green: 244 / 255, blue: 246 / 255)  // #F3F4F6
    static let textSecondary = Color(red: 163 / 255, green: 170 / 255, blue: 182 / 255)// #A3AAB6
    static let accent = Color(red: 229 / 255, green: 154 / 255, blue: 60 / 255)        // #E59A3C
    static let accentInk = Color(red: 17 / 255, green: 19 / 255, blue: 24 / 255)      // #111318
    static let errorBg = Color(red: 42 / 255, green: 18 / 255, blue: 21 / 255)         // #2A1215
    static let errorText = Color(red: 252 / 255, green: 165 / 255, blue: 165 / 255)    // #FCA5A5
    static let hairline = Color.white.opacity(0.09)
}

struct ContentView: View {
    @ObservedObject var vm: MacWallsViewModel

    var body: some View {
        HStack(spacing: 0) {
            controlRail
                .frame(width: 308)
                .background(StudioPalette.rail)

            Rectangle()
                .fill(StudioPalette.hairline)
                .frame(width: 1)

            stagePane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioPalette.canvas)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 960, minHeight: 620)
        .onExitCommand {
            if vm.isGenerating {
                vm.cancelGeneration()
            } else if vm.showLogs {
                vm.showLogs = false
            }
        }
    }

    private var controlRail: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header: product identity without decorative badges
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MacWalls Studio")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(StudioPalette.textPrimary)
                        if let doc = vm.doctor {
                            Text("\(doc.memoryGb) GiB Unified • \(doc.targetWidth)×\(doc.targetHeight)")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                        } else {
                            Text("Локальный рендер на Apple Silicon")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                        }
                    }

                    // Preset list: flat rows with an amber left bar marking real selection (R-31)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Пресеты")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(StudioPalette.textSecondary)

                        if vm.presets.isEmpty {
                            Text("Пресеты не загружены")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                                .padding(.vertical, 6)
                        } else {
                            VStack(spacing: 4) {
                                ForEach(vm.presets) { preset in
                                    let isSelected = vm.selectedPresetSlug == preset.slug
                                    Button {
                                        vm.selectPreset(preset)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Rectangle()
                                                .fill(isSelected ? StudioPalette.accent : Color.clear)
                                                .frame(width: 3, height: 26)
                                                .clipShape(RoundedRectangle(cornerRadius: 2))

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(preset.name)
                                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                                    .foregroundStyle(StudioPalette.textPrimary)
                                                    .lineLimit(1)
                                                Text("\(preset.category), seed \(preset.recommendedSeed)")
                                                    .font(.caption2)
                                                    .foregroundStyle(StudioPalette.textSecondary)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 7)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(isSelected ? StudioPalette.surface : Color.clear)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(isSelected ? StudioPalette.hairline : Color.clear, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Divider().overlay(StudioPalette.hairline)

                    // Generation parameters
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Вариант")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            Picker("Вариант", selection: $vm.mode) {
                                ForEach(WallpaperMode.allCases) { item in
                                    Text(item.title).tag(item)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Палитра и настроение")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            Picker("Палитра", selection: $vm.palette) {
                                ForEach(PaletteChoice.allCases) { item in
                                    Text(item.title).tag(item)
                                }
                            }
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Дисплей")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            Picker("Дисплей", selection: $vm.display) {
                                ForEach(DisplayTarget.allCases) { item in
                                    Text(item.title).tag(item)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Модель")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            Picker("Модель", selection: $vm.modelChoice) {
                                Text("Auto (по памяти Mac)").tag("auto")
                                Text("FLUX.2 Klein 4B").tag("flux2-klein-4b")
                                Text("FLUX.2 Klein 9B (детальнее)").tag("flux2-klein-9b")
                                Text("Z-Image Turbo (глянец Apple)").tag("z-image-turbo")
                                Text("FLUX.1 Schnell").tag("schnell")
                                Text("FLUX.1 Dev").tag("dev")
                            }
                            .labelsHidden()
                        }

                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Качество")
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textSecondary)
                                Picker("Качество", selection: $vm.quality) {
                                    ForEach(QualityChoice.allCases) { item in
                                        Text(item.title).tag(item)
                                    }
                                }
                                .labelsHidden()
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text("Цветокоррекция")
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textSecondary)
                                Picker("Цветокоррекция", selection: $vm.grade) {
                                    ForEach(ColorGradeChoice.allCases) { item in
                                        Text(item.title).tag(item)
                                    }
                                }
                                .labelsHidden()
                            }
                        }

                        if vm.mode != .dynamic {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Варианты за запуск")
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textSecondary)
                                Picker("Варианты", selection: $vm.batchCount) {
                                    Text("1 обои").tag(1)
                                    Text("Серия из 3 сидов").tag(3)
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Апскейл")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            Picker("Апскейл", selection: $vm.upscaler) {
                                ForEach(UpscalerChoice.allCases) { item in
                                    Text(item.title).tag(item)
                                }
                            }
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Дополнение к промпту")
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textSecondary)
                            TextField("например: iridescent teal highlights", text: $vm.extraPrompt)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack(alignment: .bottom, spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Seed")
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textSecondary)
                                HStack(spacing: 6) {
                                    TextField("4201", text: $vm.seedText)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 84)
                                    Button {
                                        vm.randomizeSeed()
                                    } label: {
                                        Image(systemName: "dice")
                                    }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("Случайный seed")
                                    .help("Случайный seed")
                                }
                            }

                            Spacer()

                            Toggle("Menu Bar Safe", isOn: $vm.menuBarSafe)
                                .toggleStyle(.switch)
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textPrimary)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Маска глубины (Apple Vision)", isOn: $vm.depthMask)
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textPrimary)

                            if vm.depthMask {
                                Toggle("Синхронизировать с MyNotch", isOn: $vm.syncMyNotch)
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textSecondary)
                                    .padding(.leading, 12)
                            }

                            Toggle("Макет чёлки и Dock на превью", isOn: $vm.showMacOverlay)
                                .font(.caption)
                                .foregroundStyle(StudioPalette.textPrimary)

                            if vm.depthMaskImage != nil {
                                Toggle("Часы за маской глубины", isOn: $vm.showDepthClockPreview)
                                    .font(.caption)
                                    .foregroundStyle(StudioPalette.textPrimary)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(16)
            }

            Divider().overlay(StudioPalette.hairline)

            // Primary actions anchored at bottom of rail
            VStack(spacing: 8) {
                if vm.isGenerating {
                    Button(role: .destructive) {
                        vm.cancelGeneration()
                    } label: {
                        Label("Остановить (\(vm.formattedElapsed))", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                } else {
                    Button {
                        vm.generate(applyAfter: false)
                    } label: {
                        Text("Создать обои")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(StudioPalette.accentInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.accent))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.return, modifiers: [.command])
                }

                HStack(spacing: 8) {
                    Button {
                        vm.applyCurrentWallpaper()
                    } label: {
                        Label("На экран", systemImage: "desktopcomputer")
                            .font(.caption.weight(.medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(vm.latestOutputURL == nil || vm.isGenerating)

                    Button {
                        vm.extractDepthMaskOnly()
                    } label: {
                        Label("Маска", systemImage: "square.on.square.dashed")
                            .font(.caption.weight(.medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(vm.previewImage == nil || vm.isGenerating)
                }
            }
            .padding(14)
        }
    }

    private var stagePane: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top bar: factual stage + elapsed timer + progress
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(vm.statusText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(StudioPalette.textPrimary)

                    Spacer()

                    if vm.isGenerating || vm.elapsedSeconds > 0 {
                        Text("\(vm.currentStageLabel) • \(vm.formattedElapsed)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(StudioPalette.accent)
                    } else if let doc = vm.doctor {
                        Text("\(doc.model) • \(doc.quantize)-bit • \(doc.steps) шагов")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(StudioPalette.textSecondary)
                    }
                }

                ProgressView(value: vm.progress, total: 1.0)
                    .progressViewStyle(.linear)
                    .tint(StudioPalette.accent)

                if let err = vm.errorMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(StudioPalette.errorText)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(StudioPalette.errorText)
                            .lineLimit(2)
                        Spacer()
                        Button("Журнал") {
                            vm.showLogs = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("Скрыть") {
                            vm.clearError()
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(StudioPalette.errorText)
                        .font(.caption)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.errorBg))
                }
            }

            // Primary focal point: 16:10 MacBook Retina Stage
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)

                if let image = vm.previewImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipped()

                    if vm.showDepthClockPreview, let mask = vm.depthMaskImage {
                        VStack(spacing: 2) {
                            Text("MACOS DEPTH LAYER")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.4)
                                .foregroundStyle(.white.opacity(0.86))
                            Text("10:25")
                                .font(.system(size: 86, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.92))
                                .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 38)
                        .allowsHitTesting(false)

                        Image(nsImage: mask)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .clipped()
                            .allowsHitTesting(false)
                    }
                } else {
                    emptyStageView
                }

                if vm.showMacOverlay {
                    macOSChromeOverlay
                }
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(StudioPalette.hairline, lineWidth: 1)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Batch switcher strip (only rendered when multi-seed series generated real variants)
            if !vm.generatedBatchURLs.isEmpty {
                HStack(spacing: 8) {
                    Text("Варианты серии:")
                        .font(.caption)
                        .foregroundStyle(StudioPalette.textSecondary)

                    ForEach(Array(vm.generatedBatchURLs.enumerated()), id: \.element) { idx, itemURL in
                        let isSelected = vm.latestOutputURL == itemURL
                        Button {
                            vm.selectBatchVariant(itemURL)
                        } label: {
                            Text("#\(idx + 1)")
                                .font(.caption.monospacedDigit().weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? StudioPalette.accentInk : StudioPalette.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isSelected ? StudioPalette.accent : StudioPalette.surface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? StudioPalette.accent : StudioPalette.hairline, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
            }

            // Bottom metadata & utilities (no decorative pill stacks)
            HStack(spacing: 12) {
                if let url = vm.latestOutputURL {
                    Text(url.lastPathComponent)
                        .font(.caption.monospaced())
                        .foregroundStyle(StudioPalette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(vm.outputDirectory.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(StudioPalette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if vm.depthMaskImage != nil {
                    Text("• Depth Mask PNG")
                        .font(.caption)
                        .foregroundStyle(StudioPalette.accent)
                }

                Spacer()

                if let url = vm.latestOutputURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Показать в Finder", systemImage: "folder")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    vm.showLogs.toggle()
                } label: {
                    Label(vm.showLogs ? "Скрыть журнал" : "Журнал", systemImage: "terminal")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }

            if vm.showLogs {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if vm.logs.isEmpty {
                            Text("Записи журнала появятся после запуска генерации.")
                                .font(.caption2.monospaced())
                                .foregroundStyle(StudioPalette.textSecondary)
                        } else {
                            ForEach(Array(vm.logs.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(StudioPalette.textSecondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(10)
                }
                .frame(height: 125)
                .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.rail))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioPalette.hairline, lineWidth: 1))
            }
        }
        .padding(20)
        .onChange(of: vm.display) { _, _ in
            vm.refreshDoctorForDisplay()
        }
        .onChange(of: vm.quality) { _, _ in
            vm.refreshDoctorForDisplay()
        }
        .onChange(of: vm.mode) { _, _ in
            vm.loadExistingPreviewForSelection()
        }
        .onChange(of: vm.selectedPresetSlug) { _, _ in
            vm.loadExistingPreviewForSelection()
        }
    }

    private var emptyStageView: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 34))
                .foregroundStyle(StudioPalette.textSecondary)

            VStack(spacing: 4) {
                Text(vm.selectedPreset?.name ?? vm.selectedPresetSlug)
                    .font(.headline)
                    .foregroundStyle(StudioPalette.textPrimary)
                Text("Для режима «\(vm.mode.title)» ещё нет готового файла в \(vm.outputDirectory.lastPathComponent).")
                    .font(.caption)
                    .foregroundStyle(StudioPalette.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if !vm.isGenerating {
                Button {
                    vm.generate(applyAfter: false)
                } label: {
                    Text("Создать обои сейчас")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(StudioPalette.accentInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 7).fill(StudioPalette.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
    }

    private var macOSChromeOverlay: some View {
        VStack {
            ZStack {
                HStack(spacing: 12) {
                    Image(systemName: "apple.logo")
                    Text("Finder").fontWeight(.semibold)
                    Text("Файл").opacity(0.8)
                    Text("Правка").opacity(0.8)
                    Spacer()
                    Image(systemName: "wifi")
                    Text("100%")
                    Text("10:25")
                }
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    LinearGradient(
                        colors: [.black.opacity(0.55), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // MacBook Notch silhouette
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 7,
                    bottomTrailingRadius: 7,
                    topTrailingRadius: 0
                )
                .fill(Color.black)
                .frame(width: 96, height: 18)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .frame(height: 24)

            Spacer()

            // Single deliberate glassmorphic element on the whole screen (R-10)
            HStack(spacing: 8) {
                ForEach([Color.blue, Color.gray, StudioPalette.accent, Color.green], id: \.self) { tint in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(tint.opacity(0.9))
                        .frame(width: 20, height: 20)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.bottom, 8)
        }
        .allowsHitTesting(false)
    }
}
