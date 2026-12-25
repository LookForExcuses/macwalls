import AppKit
import Darwin
import Foundation

public struct ResolvedToolchain: Sendable {
    public let executablePath: String
    public let repoRoot: URL?
    public let environment: [String: String]
}

@MainActor
public final class MacWallsViewModel: ObservableObject {
    @Published public var presets: [PresetItem] = []
    @Published public var doctor: DoctorInfo?
    @Published public var selectedPresetSlug: String = "sequoia-prism"
    @Published public var mode: WallpaperMode = .dark
    @Published public var display: DisplayTarget = .auto
    @Published public var palette: PaletteChoice = .auto
    @Published public var quality: QualityChoice = .studio
    @Published public var grade: ColorGradeChoice = .vivid
    @Published public var batchCount: Int = 1
    @Published public var upscaler: UpscalerChoice = .auto
    @Published public var modelChoice: String = "auto"
    @Published public var extraPrompt: String = ""
    @Published public var seedText: String = "4201"
    @Published public var menuBarSafe: Bool = true
    @Published public var depthMask: Bool = false
    @Published public var syncMyNotch: Bool = false
    @Published public var showDepthClockPreview: Bool = true
    @Published public var showMacOverlay: Bool = true

    @Published public var isGenerating: Bool = false
    @Published public var currentStep: Int = 0
    @Published public var totalSteps: Int = 8
    @Published public var currentBatchIndex: Int = 1
    @Published public var batchTotal: Int = 1
    @Published public var progress: Double = 0.0
    @Published public var currentStageLabel: String = "Ожидание"
    @Published public var elapsedSeconds: Int = 0
    @Published public var statusText: String = "Готов к генерации"
    @Published public var previewImage: NSImage?
    @Published public var depthMaskImage: NSImage?
    @Published public var generatedBatchURLs: [URL] = []
    @Published public var latestOutputURL: URL?
    @Published public var latestDepthMaskURL: URL?
    @Published public var logs: [String] = []
    @Published public var showLogs: Bool = false
    @Published public var errorMessage: String?

    private var activeProcess: Process?
    private var pollTimer: Timer?
    private var activeStepwiseDir: URL?
    private var lastLoadedStepURL: URL?
    private var generationStartedAt: Date?
    private var isInPostGenerationStage: Bool = false

    public let outputDirectory: URL

    public init(outputDirectory: URL? = nil) {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
        self.outputDirectory = outputDirectory ?? pictures.appendingPathComponent("MacWalls", isDirectory: true)
        loadExistingPreviewForSelection()
    }

    public var selectedPreset: PresetItem? {
        presets.first { $0.slug == selectedPresetSlug }
    }

    public var formattedElapsed: String {
        let mins = elapsedSeconds / 60
        let secs = elapsedSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public func bootstrap() {
        Task {
            await refreshEnvironment()
        }
    }

    public func refreshEnvironment() async {
        let toolchain = Self.resolveToolchain()
        appendLog("CLI: \(toolchain.executablePath)")
        if let root = toolchain.repoRoot {
            appendLog("Repo: \(root.path)")
        }

        async let fetchedDoctor: DoctorInfo? = Self.runJSONCommand(
            toolchain: toolchain,
            arguments: ["doctor", "--display", display.rawValue, "--quality", quality.rawValue, "--json"],
            as: DoctorInfo.self
        )
        async let fetchedPresets: [PresetItem]? = Self.runJSONCommand(
            toolchain: toolchain,
            arguments: ["presets", "--json"],
            as: [PresetItem].self
        )

        let doc = await fetchedDoctor
        let list = await fetchedPresets

        if let doc {
            self.doctor = doc
            self.totalSteps = max(1, doc.steps)
            self.statusText = "Готов (\(doc.targetWidth)×\(doc.targetHeight), \(doc.model), \(doc.quantize)-bit)"
        } else {
            self.statusText = "CLI macwalls не найден, проверьте путь к репозиторию"
            self.errorMessage = "Исполняемый файл macwalls не найден в PATH или рядом с приложением."
        }

        if let list, !list.isEmpty {
            self.presets = list
            if !list.contains(where: { $0.slug == selectedPresetSlug }) {
                selectedPresetSlug = list[0].slug
            }
            if let current = selectedPreset {
                seedText = String(current.recommendedSeed)
            }
            loadExistingPreviewForSelection()
        }
    }

    public func refreshDoctorForDisplay() {
        Task {
            let toolchain = Self.resolveToolchain()
            if let doc = await Self.runJSONCommand(
                toolchain: toolchain,
                arguments: ["doctor", "--display", display.rawValue, "--quality", quality.rawValue, "--json"],
                as: DoctorInfo.self
            ) {
                self.doctor = doc
                self.totalSteps = max(1, doc.steps)
                if !self.isGenerating {
                    self.statusText = "Готов (\(doc.targetWidth)×\(doc.targetHeight), \(doc.model), \(doc.quantize)-bit)"
                }
            }
        }
    }

    public func selectBatchVariant(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path),
              let img = NSImage(contentsOf: url) else {
            return
        }
        previewImage = img
        latestOutputURL = url
        depthMaskImage = nil
        let stem = url.deletingPathExtension().lastPathComponent
        let maskURL = url.deletingLastPathComponent().appendingPathComponent("\(stem).depth-mask.png")
        if FileManager.default.fileExists(atPath: maskURL.path),
           let maskImg = NSImage(contentsOf: maskURL) {
            depthMaskImage = maskImg
            latestDepthMaskURL = maskURL
        }
    }

    public func selectPreset(_ preset: PresetItem) {
        selectedPresetSlug = preset.slug
        seedText = String(preset.recommendedSeed)
        menuBarSafe = preset.menuBarSafe
        loadExistingPreviewForSelection()
    }

    public func randomizeSeed() {
        seedText = String(Int.random(in: 1000...99999))
    }

    public func clearError() {
        errorMessage = nil
    }

    public func generate(applyAfter: Bool = false) {
        guard !isGenerating else { return }
        errorMessage = nil
        logs.removeAll()
        depthMaskImage = nil
        latestDepthMaskURL = nil
        generatedBatchURLs.removeAll()

        let toolchain = Self.resolveToolchain()
        let stepwiseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("macwalls-steps-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: stepwiseDir, withIntermediateDirectories: true)

        let effectiveBatch = mode == .dynamic ? 1 : max(1, min(6, batchCount))
        let parsedSeed = Int(seedText.trimmingCharacters(in: .whitespacesAndNewlines))
        let request = GenerationRequest(
            presetSlug: selectedPresetSlug,
            mode: mode,
            display: display,
            upscaler: upscaler,
            palette: palette,
            quality: quality,
            grade: grade,
            batchCount: effectiveBatch,
            modelOverride: modelChoice,
            extraPrompt: extraPrompt,
            seed: parsedSeed,
            outputDir: outputDirectory,
            stepwiseDir: stepwiseDir,
            menuBarSafe: menuBarSafe,
            depthMask: depthMask,
            syncMyNotch: syncMyNotch,
            applyNow: applyAfter
        )

        let args = buildMacwallsCLIArguments(for: request)
        appendLog("$ macwalls " + args.joined(separator: " "))

        isGenerating = true
        isInPostGenerationStage = false
        currentStep = 0
        currentBatchIndex = 1
        batchTotal = effectiveBatch
        progress = 0.05
        elapsedSeconds = 0
        generationStartedAt = Date()
        currentStageLabel = "Запуск MLX"
        statusText = "Подготовка модели и параметров..."
        activeStepwiseDir = stepwiseDir
        lastLoadedStepURL = nil

        let process = Process()
        process.executableURL = URL(fileURLWithPath: toolchain.executablePath)
        process.arguments = args
        process.environment = toolchain.environment
        if let root = toolchain.repoRoot {
            process.currentDirectoryURL = root
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(whereSeparator: \.isNewline).map(String.init)
            Task { @MainActor [weak self] in
                guard let self else { return }
                for line in lines {
                    self.handleOutputLine(line)
                }
            }
        }

        process.terminationHandler = { [weak self] proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                self?.handleTermination(status: proc.terminationStatus, request: request, stepwiseDir: stepwiseDir)
            }
        }

        do {
            try process.run()
            activeProcess = process
            startStepwisePolling(stepwiseDir: stepwiseDir)
        } catch {
            isGenerating = false
            progress = 0
            currentStageLabel = "Ошибка"
            errorMessage = "Не удалось запустить macwalls: \(error.localizedDescription)"
            statusText = "Ошибка запуска"
            try? FileManager.default.removeItem(at: stepwiseDir)
        }
    }

    public func cancelGeneration() {
        guard let proc = activeProcess else { return }
        let parentPid = proc.processIdentifier
        terminateChildProcesses(of: parentPid)
        proc.terminate()
        stopStepwisePolling()
        isGenerating = false
        isInPostGenerationStage = false
        currentStageLabel = "Отменено"
        statusText = "Генерация остановлена"
        appendLog("Процесс остановлен пользователем (PID \(parentPid)).")
        if let dir = activeStepwiseDir {
            try? FileManager.default.removeItem(at: dir)
            activeStepwiseDir = nil
        }
    }

    public func extractDepthMaskOnly() {
        guard !isGenerating else { return }
        guard let sourceURL = currentPreviewFileURL() else {
            errorMessage = "Сначала создайте PNG-файл обоев для выбранного пресета."
            return
        }

        errorMessage = nil
        let toolchain = Self.resolveToolchain()
        var args = ["depth-mask", sourceURL.path]
        if syncMyNotch {
            args.append("--sync-mynotch")
        }
        appendLog("$ macwalls " + args.joined(separator: " "))
        isGenerating = true
        isInPostGenerationStage = true
        progress = 0.45
        elapsedSeconds = 0
        generationStartedAt = Date()
        currentStageLabel = "Маска глубины"
        statusText = "Извлечение маски переднего плана (Vision)..."

        let process = Process()
        process.executableURL = URL(fileURLWithPath: toolchain.executablePath)
        process.arguments = args
        process.environment = toolchain.environment
        if let root = toolchain.repoRoot {
            process.currentDirectoryURL = root
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(whereSeparator: \.isNewline).map(String.init)
            Task { @MainActor [weak self] in
                lines.forEach { self?.handleOutputLine($0) }
            }
        }

        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let maskURL = sourceURL.deletingLastPathComponent().appendingPathComponent("\(stem).depth-mask.png")

        process.terminationHandler = { [weak self] proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.stopStepwisePolling()
                self.activeProcess = nil
                self.isGenerating = false
                self.isInPostGenerationStage = false
                if proc.terminationStatus == 0 {
                    if FileManager.default.fileExists(atPath: maskURL.path),
                       let img = NSImage(contentsOf: maskURL) {
                        self.depthMaskImage = img
                        self.latestDepthMaskURL = maskURL
                        self.showDepthClockPreview = true
                    }
                    self.progress = 1.0
                    self.currentStageLabel = "Готово"
                    self.statusText = "Маска глубины сохранена"
                } else {
                    self.progress = 0
                    self.currentStageLabel = "Ошибка"
                    self.statusText = "Ошибка извлечения маски (код \(proc.terminationStatus))"
                    self.errorMessage = self.logs.last ?? "Не удалось извлечь маску глубины."
                }
            }
        }

        do {
            try process.run()
            activeProcess = process
            startStepwisePolling(stepwiseDir: nil)
        } catch {
            isGenerating = false
            isInPostGenerationStage = false
            progress = 0
            currentStageLabel = "Ошибка"
            errorMessage = "Не удалось запустить macwalls depth-mask: \(error.localizedDescription)"
            statusText = "Ошибка запуска"
        }
    }

    public func applyCurrentWallpaper() {
        guard let url = latestOutputURL, FileManager.default.fileExists(atPath: url.path) else {
            errorMessage = "Нет готового файла обоев для установки."
            return
        }
        do {
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
            }
            statusText = "Обои установлены на все экраны"
            appendLog("Applied via NSWorkspace: \(url.path)")
        } catch {
            errorMessage = "Ошибка установки обоев: \(error.localizedDescription)"
        }
    }

    public func loadExistingPreviewForSelection() {
        guard !isGenerating else { return }
        let previewVariant = mode == .light ? "light" : "dark"
        let pngCandidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-\(previewVariant).png")
        let heicCandidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-dynamic.heic")

        if mode == .dynamic {
            latestOutputURL = FileManager.default.fileExists(atPath: heicCandidate.path) ? heicCandidate : nil
        } else {
            latestOutputURL = FileManager.default.fileExists(atPath: pngCandidate.path) ? pngCandidate : nil
        }

        if FileManager.default.fileExists(atPath: pngCandidate.path),
           let img = NSImage(contentsOf: pngCandidate) {
            previewImage = img
        } else {
            previewImage = nil
        }

        let maskCandidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-\(previewVariant).depth-mask.png")
        if FileManager.default.fileExists(atPath: maskCandidate.path),
           let maskImg = NSImage(contentsOf: maskCandidate) {
            depthMaskImage = maskImg
            latestDepthMaskURL = maskCandidate
        } else {
            depthMaskImage = nil
            latestDepthMaskURL = nil
        }
    }

    private func handleOutputLine(_ line: String) {
        appendLog(line)
        guard line.hasPrefix("[macwalls:stage] ") else { return }
        let payload = String(line.dropFirst("[macwalls:stage] ".count))

        if payload.hasPrefix("batch ") {
            if let index = Self.extractInt(named: "index", from: payload) {
                currentBatchIndex = index
            }
            if let total = Self.extractInt(named: "total", from: payload) {
                batchTotal = total
            }
            isInPostGenerationStage = false
            lastLoadedStepURL = nil
            currentStageLabel = "Вариант \(currentBatchIndex)/\(batchTotal)"
            statusText = "Подготовка варианта \(currentBatchIndex) из \(batchTotal)..."
        } else if payload.hasPrefix("generate") {
            isInPostGenerationStage = false
            if let stepsCount = Self.extractInt(named: "steps", from: payload) {
                totalSteps = max(1, stepsCount)
            }
            if let dir = activeStepwiseDir {
                try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                    .forEach { try? FileManager.default.removeItem(at: $0) }
                lastLoadedStepURL = nil
            }
            currentStageLabel = batchTotal > 1 ? "Вариант \(currentBatchIndex)/\(batchTotal) • MLX" : "Диффузия MLX"
            statusText = "Генерация базового изображения..."
            progress = max(progress, 0.12)
        } else if payload.hasPrefix("preview ") {
            let prefix = "preview output="
            if payload.hasPrefix(prefix) {
                let path = String(payload.dropFirst(prefix.count))
                let url = URL(fileURLWithPath: path)
                if FileManager.default.fileExists(atPath: url.path) {
                    if !generatedBatchURLs.contains(url) {
                        generatedBatchURLs.append(url)
                    }
                    latestOutputURL = url
                    if let img = NSImage(contentsOf: url) {
                        previewImage = img
                    }
                }
            }
        } else if payload.hasPrefix("upscale") {
            isInPostGenerationStage = true
            let isSeedVR2 = payload.contains("backend=seedvr2")
            currentStageLabel = isSeedVR2 ? "Апскейл SeedVR2" : "Студия Retina + P3"
            statusText = isSeedVR2
                ? "Апскейл SeedVR2 (при первом запуске скачиваются веса)..."
                : "Цветокоррекция Vivid XDR и профиль Display P3..."
            progress = max(progress, 0.84)
        } else if payload.hasPrefix("package-heic") {
            isInPostGenerationStage = true
            currentStageLabel = "Сборка .heic"
            statusText = "Упаковка динамических обоев..."
            progress = max(progress, 0.90)
        } else if payload.hasPrefix("depth-mask") {
            isInPostGenerationStage = true
            currentStageLabel = "Маска глубины"
            statusText = "Вырезание переднего плана через Apple Vision..."
            progress = max(progress, 0.94)
        } else if payload.hasPrefix("apply") {
            isInPostGenerationStage = true
            currentStageLabel = "Рабочий стол"
            statusText = "Установка обоев на экраны..."
            progress = max(progress, 0.98)
        } else if payload.hasPrefix("done") {
            progress = 1.0
            currentStageLabel = "Готово"
        }
    }

    private func currentPreviewFileURL() -> URL? {
        if let latest = latestOutputURL, latest.pathExtension.lowercased() == "png",
           FileManager.default.fileExists(atPath: latest.path) {
            return latest
        }
        let variant = mode == .light ? "light" : "dark"
        let candidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-\(variant).png")
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    private func startStepwisePolling(stepwiseDir: URL?) {
        stopStepwisePolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let started = self.generationStartedAt {
                    self.elapsedSeconds = max(0, Int(Date().timeIntervalSince(started)))
                }
                if let stepwiseDir, !self.isInPostGenerationStage {
                    self.pollStepwiseFolder(stepwiseDir)
                }
            }
        }
    }

    private func stopStepwisePolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func pollStepwiseFolder(_ dir: URL) {
        let images = sortedStepwiseImages(in: dir)
        guard let latest = images.last else { return }

        // mflux saves 1 init preview + N step previews; clamp cleanly to expectedSteps.
        let expectedSteps = mode == .dynamic ? max(1, totalSteps * 2) : max(1, totalSteps)
        let inferredStep = min(expectedSteps, max(1, images.count - 1))
        currentStep = min(totalSteps, max(1, inferredStep))
        let itemFraction = Double(inferredStep) / Double(expectedSteps)
        if batchTotal > 1 {
            let overall = (Double(currentBatchIndex - 1) + itemFraction) / Double(batchTotal)
            progress = min(0.92, 0.08 + overall * 0.82)
            currentStageLabel = "Вариант \(currentBatchIndex)/\(batchTotal) • Шаг \(inferredStep)/\(expectedSteps)"
            statusText = "Серия \(currentBatchIndex)/\(batchTotal): шаг \(inferredStep) из \(expectedSteps)"
        } else {
            progress = min(0.78, 0.14 + itemFraction * 0.64)
            currentStageLabel = "Шаг \(inferredStep) из \(expectedSteps)"
            statusText = "Диффузия MLX: шаг \(inferredStep) из \(expectedSteps)"
        }

        if latest != lastLoadedStepURL, let img = NSImage(contentsOf: latest) {
            previewImage = img
            lastLoadedStepURL = latest
        }
    }

    private static func extractInt(named key: String, from payload: String) -> Int? {
        for token in payload.split(separator: " ") where token.hasPrefix("\(key)=") {
            if let value = Int(token.dropFirst(key.count + 1)) {
                return value
            }
        }
        return nil
    }

    private func handleTermination(status: Int32, request: GenerationRequest, stepwiseDir: URL) {
        stopStepwisePolling()
        activeProcess = nil
        isGenerating = false
        isInPostGenerationStage = false
        try? FileManager.default.removeItem(at: stepwiseDir)
        activeStepwiseDir = nil

        if status == 0 {
            let preferredURL = generatedBatchURLs.last ?? request.finalOutputURL
            if FileManager.default.fileExists(atPath: preferredURL.path) {
                latestOutputURL = preferredURL
                let previewURL = generatedBatchURLs.last ?? request.previewImageURL
                if let img = NSImage(contentsOf: previewURL) {
                    previewImage = img
                } else if preferredURL.pathExtension.lowercased() == "png", let img = NSImage(contentsOf: preferredURL) {
                    previewImage = img
                }
            }
            let maskURL = request.expectedDepthMaskURL
            if FileManager.default.fileExists(atPath: maskURL.path), let maskImg = NSImage(contentsOf: maskURL) {
                depthMaskImage = maskImg
                latestDepthMaskURL = maskURL
            }
            currentStep = totalSteps
            progress = 1.0
            currentStageLabel = "Готово"
            statusText = "Готово: \(preferredURL.lastPathComponent)"
        } else {
            progress = 0
            currentStageLabel = "Ошибка"
            statusText = "Сбой генерации (код \(status))"
            if errorMessage == nil {
                errorMessage = logs.last ?? "Процесс завершился с кодом \(status). Откройте журнал для деталей."
            }
        }
    }

    private func terminateChildProcesses(of parentPid: Int32) {
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-TERM", "-P", String(parentPid)]
        try? pkill.run()
        pkill.waitUntilExit()
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        if logs.count > 250 {
            logs.removeFirst(logs.count - 250)
        }
    }

    public static func resolveToolchain() -> ResolvedToolchain {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var env = ProcessInfo.processInfo.environment
        let extraPaths = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
        ]
        let existingPath = env["PATH"] ?? ""
        var candidates: [URL] = []

        if let envRoot = env["MACWALLS_REPO_ROOT"] {
            candidates.append(URL(fileURLWithPath: envRoot, isDirectory: true))
        }
        if let plistRoot = Bundle.main.infoDictionary?["MACWALLS_REPO_ROOT"] as? String {
            candidates.append(URL(fileURLWithPath: plistRoot, isDirectory: true))
        }

        // Walk upwards from current directory and bundle path to locate the macwalls repo.
        for startPath in [fm.currentDirectoryPath, Bundle.main.bundlePath] {
            var dir = URL(fileURLWithPath: startPath, isDirectory: true)
            for _ in 0..<6 {
                candidates.append(dir)
                dir.deleteLastPathComponent()
            }
        }

        var matchedRoot: URL?
        var executable = "macwalls"
        for root in candidates {
            let venvBin = root.appendingPathComponent(".venv/bin/macwalls").path
            let presetsDir = root.appendingPathComponent("presets").path
            if fm.isExecutableFile(atPath: venvBin) && fm.fileExists(atPath: presetsDir) {
                matchedRoot = root
                executable = venvBin
                break
            }
        }

        var pathComponents = extraPaths
        if let matchedRoot {
            pathComponents.insert(matchedRoot.appendingPathComponent(".venv/bin").path, at: 0)
        }
        if !existingPath.isEmpty {
            pathComponents.append(existingPath)
        }
        env["PATH"] = pathComponents.joined(separator: ":")

        if executable == "macwalls" {
            for prefix in extraPaths {
                let candidate = "\(prefix)/macwalls"
                if fm.isExecutableFile(atPath: candidate) {
                    executable = candidate
                    break
                }
            }
        }

        return ResolvedToolchain(executablePath: executable, repoRoot: matchedRoot, environment: env)
    }

    private static func runJSONCommand<T: Decodable>(
        toolchain: ResolvedToolchain,
        arguments: [String],
        as type: T.Type
    ) async -> T? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: toolchain.executablePath)
                process.arguments = arguments
                process.environment = toolchain.environment
                if let root = toolchain.repoRoot {
                    process.currentDirectoryURL = root
                }

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe()

                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let decoded = try JSONDecoder().decode(T.self, from: data)
                    continuation.resume(returning: decoded)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
