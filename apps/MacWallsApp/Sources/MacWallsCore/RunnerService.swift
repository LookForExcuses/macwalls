import AppKit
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
    @Published public var selectedPresetSlug: String = "futuristic-titanium"
    @Published public var mode: WallpaperMode = .dark
    @Published public var display: DisplayTarget = .auto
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
    @Published public var totalSteps: Int = 4
    @Published public var progress: Double = 0.0
    @Published public var statusText: String = "Готов к генерации"
    @Published public var previewImage: NSImage?
    @Published public var depthMaskImage: NSImage?
    @Published public var latestOutputURL: URL?
    @Published public var latestDepthMaskURL: URL?
    @Published public var logs: [String] = []
    @Published public var showLogs: Bool = false
    @Published public var errorMessage: String?

    private var activeProcess: Process?
    private var pollTimer: Timer?
    private var activeStepwiseDir: URL?
    private var lastLoadedStepURL: URL?

    public let outputDirectory: URL

    public init(outputDirectory: URL? = nil) {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
        self.outputDirectory = outputDirectory ?? pictures.appendingPathComponent("MacWalls", isDirectory: true)
        loadExistingPreviewIfPresent()
    }

    public var selectedPreset: PresetItem? {
        presets.first { $0.slug == selectedPresetSlug }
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
            arguments: ["doctor", "--display", display.rawValue, "--json"],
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
            self.statusText = "Готов • \(doc.targetWidth)×\(doc.targetHeight) (\(doc.model), \(doc.quantize)-bit)"
        } else {
            self.statusText = "CLI macwalls не найден — проверьте путь к репозиторию"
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
                arguments: ["doctor", "--display", display.rawValue, "--json"],
                as: DoctorInfo.self
            ) {
                self.doctor = doc
                self.totalSteps = max(1, doc.steps)
                if !self.isGenerating {
                    self.statusText = "Готов • \(doc.targetWidth)×\(doc.targetHeight) (\(doc.model), \(doc.quantize)-bit)"
                }
            }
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

    public func generate(applyAfter: Bool = false) {
        guard !isGenerating else { return }
        errorMessage = nil
        logs.removeAll()
        depthMaskImage = nil
        latestDepthMaskURL = nil

        let toolchain = Self.resolveToolchain()
        let stepwiseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("macwalls-steps-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: stepwiseDir, withIntermediateDirectories: true)

        let parsedSeed = Int(seedText.trimmingCharacters(in: .whitespacesAndNewlines))
        let request = GenerationRequest(
            presetSlug: selectedPresetSlug,
            mode: mode,
            display: display,
            upscaler: upscaler,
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
        currentStep = 0
        progress = 0.05
        statusText = "Запуск MLX-пайплайна…"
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
                    self.appendLog(line)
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
            errorMessage = "Не удалось запустить macwalls: \(error.localizedDescription)"
            statusText = "Ошибка запуска"
            try? FileManager.default.removeItem(at: stepwiseDir)
        }
    }

    public func cancelGeneration() {
        activeProcess?.terminate()
        stopStepwisePolling()
        isGenerating = false
        statusText = "Отменено пользователем"
        appendLog("Процесс остановлен пользователем.")
        if let dir = activeStepwiseDir {
            try? FileManager.default.removeItem(at: dir)
            activeStepwiseDir = nil
        }
    }

    public func extractDepthMaskOnly() {
        guard !isGenerating else { return }
        guard let sourceURL = currentPreviewFileURL() else {
            errorMessage = "Нет готового PNG-файла для извлечения маски."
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
        progress = 0.45
        statusText = "Извлечение Depth Clock маски (Apple Vision)…"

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
                lines.forEach { self?.appendLog($0) }
            }
        }

        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let maskURL = sourceURL.deletingLastPathComponent().appendingPathComponent("\(stem).depth-mask.png")

        process.terminationHandler = { [weak self] proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeProcess = nil
                self.isGenerating = false
                if proc.terminationStatus == 0 {
                    if FileManager.default.fileExists(atPath: maskURL.path),
                       let img = NSImage(contentsOf: maskURL) {
                        self.depthMaskImage = img
                        self.latestDepthMaskURL = maskURL
                        self.showDepthClockPreview = true
                    }
                    self.progress = 1.0
                    self.statusText = "Depth Clock маска готова"
                } else {
                    self.progress = 0
                    self.statusText = "Ошибка depth-mask (код \(proc.terminationStatus))"
                    self.errorMessage = self.logs.last ?? "Не удалось извлечь маску"
                }
            }
        }

        do {
            try process.run()
            activeProcess = process
        } catch {
            isGenerating = false
            progress = 0
            errorMessage = "Не удалось запустить macwalls depth-mask: \(error.localizedDescription)"
            statusText = "Ошибка запуска"
        }
    }

    public func applyCurrentWallpaper() {
        guard let url = latestOutputURL, FileManager.default.fileExists(atPath: url.path) else {
            errorMessage = "Сначала сгенерируйте файл обоев."
            return
        }
        do {
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
            }
            statusText = "Обои применены на все экраны!"
            appendLog("Applied via NSWorkspace: \(url.path)")
        } catch {
            errorMessage = "Ошибка применения обоев: \(error.localizedDescription)"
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

    private func startStepwisePolling(stepwiseDir: URL) {
        stopStepwisePolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollStepwiseFolder(stepwiseDir)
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
        progress = min(0.92, 0.1 + (Double(inferredStep) / Double(expectedSteps)) * 0.8)
        statusText = "Генерация MLX • шаг \(inferredStep)/\(expectedSteps)…"

        if latest != lastLoadedStepURL, let img = NSImage(contentsOf: latest) {
            previewImage = img
            lastLoadedStepURL = latest
        }
    }

    private func handleTermination(status: Int32, request: GenerationRequest, stepwiseDir: URL) {
        stopStepwisePolling()
        activeProcess = nil
        isGenerating = false
        try? FileManager.default.removeItem(at: stepwiseDir)
        activeStepwiseDir = nil

        if status == 0 {
            let finalURL = request.finalOutputURL
            if FileManager.default.fileExists(atPath: finalURL.path) {
                latestOutputURL = finalURL
                let previewURL = request.previewImageURL
                if let img = NSImage(contentsOf: previewURL) {
                    previewImage = img
                } else if finalURL.pathExtension.lowercased() == "png", let img = NSImage(contentsOf: finalURL) {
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
            statusText = "Готово • \(finalURL.lastPathComponent)"
        } else {
            progress = 0
            statusText = "Ошибка генерации (код \(status))"
            if errorMessage == nil {
                errorMessage = logs.last ?? "Процесс завершился с кодом \(status)"
            }
        }
    }

    public func loadExistingPreviewForSelection() {
        guard !isGenerating else { return }
        let previewVariant = mode == .light ? "light" : "dark"
        let pngCandidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-\(previewVariant).png")
        let heicCandidate = outputDirectory.appendingPathComponent("\(selectedPresetSlug)-dynamic.heic")

        if mode == .dynamic, FileManager.default.fileExists(atPath: heicCandidate.path) {
            latestOutputURL = heicCandidate
        } else if FileManager.default.fileExists(atPath: pngCandidate.path) {
            latestOutputURL = pngCandidate
        }

        if FileManager.default.fileExists(atPath: pngCandidate.path),
           let img = NSImage(contentsOf: pngCandidate) {
            previewImage = img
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

    private func loadExistingPreviewIfPresent() {
        loadExistingPreviewForSelection()
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        if logs.count > 200 {
            logs.removeFirst(logs.count - 200)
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
