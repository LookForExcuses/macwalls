import MacWallsCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var vm: MacWallsViewModel

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 270, ideal: 300, max: 340)
        } detail: {
            detailPane
        }
        .frame(minWidth: 920, minHeight: 600)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Пресеты для Mac")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    ForEach(vm.presets) { preset in
                        Button {
                            vm.selectPreset(preset)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Text("\(preset.category) • seed \(preset.recommendedSeed)")
                                        .font(.caption2)
                                        .foregroundStyle(vm.selectedPresetSlug == preset.slug ? .white.opacity(0.85) : .secondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(vm.selectedPresetSlug == preset.slug ? Color.accentColor : Color.primary.opacity(0.05))
                            )
                            .foregroundStyle(vm.selectedPresetSlug == preset.slug ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Режим")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("Режим", selection: $vm.mode) {
                        ForEach(WallpaperMode.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Picker("Экран", selection: $vm.display) {
                        ForEach(DisplayTarget.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }

                    Picker("Модель", selection: $vm.modelChoice) {
                        Text("Auto (по RAM)").tag("auto")
                        Text("FLUX.2 Klein 4B").tag("flux2-klein-4b")
                        Text("FLUX.1 Schnell").tag("schnell")
                        Text("FLUX.1 Dev").tag("dev")
                    }

                    Picker("Апскейл", selection: $vm.upscaler) {
                        ForEach(UpscalerChoice.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Доп. модификатор промпта")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("например: subtle film grain", text: $vm.extraPrompt)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Seed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                TextField("4201", text: $vm.seedText)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 82)
                                Button {
                                    vm.randomizeSeed()
                                } label: {
                                    Image(systemName: "dice")
                                }
                                .buttonStyle(.bordered)
                                .help("Случайный seed")
                            }
                        }
                        Spacer()
                        Toggle("Menu Bar Safe", isOn: $vm.menuBarSafe)
                            .toggleStyle(.switch)
                            .font(.caption)
                    }

                    Toggle("Depth Clock маска (Vision)", isOn: $vm.depthMask)
                        .font(.caption)

                    Toggle("Синхр. с MyNotch Stage Mode", isOn: $vm.syncMyNotch)
                        .font(.caption)

                    Toggle("Показать чёлку и Dock на превью", isOn: $vm.showMacOverlay)
                        .font(.caption)

                    if vm.depthMaskImage != nil {
                        Toggle("Показать Depth Clock на превью", isOn: $vm.showDepthClockPreview)
                            .font(.caption)
                    }
                }

                Divider()

                HStack(spacing: 8) {
                    if vm.isGenerating {
                        Button(role: .destructive) {
                            vm.cancelGeneration()
                        } label: {
                            Label("Остановить", systemImage: "stop.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            vm.generate(applyAfter: false)
                        } label: {
                            Label("Сгенерировать", systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: [.command])
                    }

                    Button {
                        vm.applyCurrentWallpaper()
                    } label: {
                        Image(systemName: "desktopcomputer")
                    }
                    .buttonStyle(.bordered)
                    .help("Установить текущую картинку на все рабочие столы")
                    .disabled(vm.latestOutputURL == nil || vm.isGenerating)
                }
            }
            .padding(14)
        }
    }

    private var detailPane: some View {
        VStack(spacing: 14) {
            // Top Status & Progress Bar
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Circle()
                        .fill(vm.errorMessage != nil ? Color.red : (vm.isGenerating ? Color.orange : Color.green))
                        .frame(width: 9, height: 9)
                    Text(vm.statusText)
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    if let doc = vm.doctor {
                        Text("\(doc.memoryGb) GiB • \(doc.tier) • \(doc.model)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                ProgressView(value: vm.progress, total: 1.0)
                    .progressViewStyle(.linear)

                if let err = vm.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }

            // Retina MacBook Preview Frame
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.black)

                if let image = vm.previewImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipped()

                    if vm.showDepthClockPreview, let mask = vm.depthMaskImage {
                        VStack(spacing: 2) {
                            Text("THURSDAY, DECEMBER 24")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.6)
                                .foregroundStyle(.white.opacity(0.85))
                            Text("22:45")
                                .font(.system(size: 86, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.92))
                                .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 36)
                        .allowsHitTesting(false)

                        Image(nsImage: mask)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .clipped()
                            .allowsHitTesting(false)
                    }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text("Нажмите «Сгенерировать», чтобы увидеть пошаговое создание обоев")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                if vm.showMacOverlay {
                    macOSChromeOverlay
                }
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.primary.opacity(0.15), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)

            // Bottom Step Pills & Logs
            HStack(spacing: 8) {
                Text("Шаги:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(1...max(1, vm.totalSteps), id: \.self) { step in
                    Text("\(step)")
                        .font(.caption.monospaced())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(step <= vm.currentStep ? Color.accentColor : Color.primary.opacity(0.08))
                        )
                        .foregroundStyle(step <= vm.currentStep ? .white : .primary)
                }

                Text("P3")
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(!vm.isGenerating && vm.progress >= 1.0 ? Color.green.opacity(0.8) : Color.primary.opacity(0.08))
                    )
                    .foregroundStyle(!vm.isGenerating && vm.progress >= 1.0 ? .white : .primary)

                if vm.depthMaskImage != nil {
                    Text("Depth")
                        .font(.caption.monospaced())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.indigo.opacity(0.85)))
                        .foregroundStyle(.white)
                }

                Spacer()

                if vm.previewImage != nil {
                    Button {
                        vm.extractDepthMaskOnly()
                    } label: {
                        Label("Маска", systemImage: "square.on.square.dashed")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .help("Извлечь Depth Clock маску для текущих обоев")
                    .disabled(vm.isGenerating)
                }

                if let url = vm.latestOutputURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("В Finder", systemImage: "folder")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    vm.showLogs.toggle()
                } label: {
                    Label(vm.showLogs ? "Скрыть лог" : "Лог", systemImage: "terminal")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }

            if vm.showLogs {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(vm.logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(8)
                }
                .frame(height: 110)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
            }
        }
        .padding(18)
        .onChange(of: vm.display) { _, _ in
            vm.refreshDoctorForDisplay()
        }
        .onChange(of: vm.mode) { _, _ in
            vm.loadExistingPreviewForSelection()
        }
    }

    private var macOSChromeOverlay: some View {
        VStack {
            ZStack {
                HStack(spacing: 12) {
                    Image(systemName: "apple.logo")
                    Text("Finder").fontWeight(.semibold)
                    Text("File").opacity(0.75)
                    Text("Edit").opacity(0.75)
                    Spacer()
                    Image(systemName: "wifi")
                    Text("100%")
                    Text("22:30")
                }
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    LinearGradient(
                        colors: [.black.opacity(0.5), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // MacBook Notch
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

            // Simulated Dock
            HStack(spacing: 8) {
                ForEach([Color.blue, Color.gray, Color.orange, Color.green, Color.purple], id: \.self) { tint in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(tint.opacity(0.85))
                        .frame(width: 20, height: 20)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.bottom, 8)
        }
        .allowsHitTesting(false)
    }
}
