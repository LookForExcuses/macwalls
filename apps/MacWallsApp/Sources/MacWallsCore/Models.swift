import Foundation

public struct PresetItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { slug }
    public let slug: String
    public let name: String
    public let author: String
    public let category: String
    public let aspect: String
    public let menuBarSafe: Bool
    public let recommendedSeed: Int
    public let variants: [String]

    enum CodingKeys: String, CodingKey {
        case slug, name, author, category, aspect, variants
        case menuBarSafe = "menu_bar_safe"
        case recommendedSeed = "recommended_seed"
    }
}

public struct DoctorInfo: Codable, Sendable {
    public let version: String
    public let memoryGb: Int
    public let tier: String
    public let appleSilicon: Bool
    public let targetWidth: Int
    public let targetHeight: Int
    public let baseWidth: Int
    public let baseHeight: Int
    public let model: String
    public let quantize: Int
    public let steps: Int
    public let displayP3: Bool
    public let tools: [String: Bool]

    enum CodingKeys: String, CodingKey {
        case version, tier, model, quantize, steps, tools
        case memoryGb = "memory_gb"
        case appleSilicon = "apple_silicon"
        case targetWidth = "target_width"
        case targetHeight = "target_height"
        case baseWidth = "base_width"
        case baseHeight = "base_height"
        case displayP3 = "display_p3"
    }
}

public enum WallpaperMode: String, CaseIterable, Identifiable, Sendable {
    case dark
    case light
    case dynamic

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .dynamic: return ".heic"
        }
    }
}

public enum DisplayTarget: String, CaseIterable, Identifiable, Sendable {
    case auto
    case mbp14
    case mbp16
    case mba13
    case mba15
    case studio5k

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Auto (Текущий экран)"
        case .mbp14: return "MBP 14\" (3024×1964)"
        case .mbp16: return "MBP 16\" (3456×2234)"
        case .mba13: return "MBA 13\" (2560×1664)"
        case .mba15: return "MBA 15\" (2880×1864)"
        case .studio5k: return "Studio 5K (5120×2880)"
        }
    }
}

public enum PaletteChoice: String, CaseIterable, Identifiable, Sendable {
    case auto
    case applePrism = "apple-prism"
    case sonomaSunset = "sonoma-sunset"
    case emeraldGold = "emerald-gold"
    case montereyViolet = "monterey-violet"
    case nordicIce = "nordic-ice"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Из пресета"
        case .applePrism: return "Apple Prism (Кобальт + Коралл)"
        case .sonomaSunset: return "Солнечный закат (Янтарь)"
        case .emeraldGold: return "Изумруд и золото"
        case .montereyViolet: return "Ультрамарин и маджента"
        case .nordicIce: return "Арктический циан"
        }
    }
}

public enum QualityChoice: String, CaseIterable, Identifiable, Sendable {
    case studio
    case fast

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .studio: return "Студия (8 шагов)"
        case .fast: return "Быстро (4 шага)"
        }
    }
}

public enum ColorGradeChoice: String, CaseIterable, Identifiable, Sendable {
    case vivid
    case natural
    case raw

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .vivid: return "Vivid XDR"
        case .natural: return "Natural"
        case .raw: return "Без коррекции"
        }
    }
}

public enum UpscalerChoice: String, CaseIterable, Identifiable, Sendable {
    case auto
    case pillow
    case seedvr2
    case realesrgan

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Auto (Retina + P3, ~1с)"
        case .pillow: return "Retina Lanczos + P3 (быстро)"
        case .seedvr2: return "SeedVR2 (долгий, скачивает веса)"
        case .realesrgan: return "Real-ESRGAN x4"
        }
    }
}

public struct GenerationRequest: Sendable {
    public let presetSlug: String
    public let mode: WallpaperMode
    public let display: DisplayTarget
    public let upscaler: UpscalerChoice
    public let palette: PaletteChoice
    public let quality: QualityChoice
    public let grade: ColorGradeChoice
    public let batchCount: Int
    public let modelOverride: String?
    public let extraPrompt: String
    public let seed: Int?
    public let outputDir: URL
    public let stepwiseDir: URL
    public let menuBarSafe: Bool
    public let depthMask: Bool
    public let syncMyNotch: Bool
    public let applyNow: Bool

    public init(
        presetSlug: String,
        mode: WallpaperMode,
        display: DisplayTarget,
        upscaler: UpscalerChoice,
        palette: PaletteChoice = .auto,
        quality: QualityChoice = .studio,
        grade: ColorGradeChoice = .vivid,
        batchCount: Int = 1,
        modelOverride: String? = nil,
        extraPrompt: String,
        seed: Int?,
        outputDir: URL,
        stepwiseDir: URL,
        menuBarSafe: Bool = true,
        depthMask: Bool = false,
        syncMyNotch: Bool = false,
        applyNow: Bool = false
    ) {
        self.presetSlug = presetSlug
        self.mode = mode
        self.display = display
        self.upscaler = upscaler
        self.palette = palette
        self.quality = quality
        self.grade = grade
        self.batchCount = batchCount
        self.modelOverride = modelOverride
        self.extraPrompt = extraPrompt
        self.seed = seed
        self.outputDir = outputDir
        self.stepwiseDir = stepwiseDir
        self.menuBarSafe = menuBarSafe
        self.depthMask = depthMask
        self.syncMyNotch = syncMyNotch
        self.applyNow = applyNow
    }

    public var finalOutputURL: URL {
        switch mode {
        case .dark:
            return outputDir.appendingPathComponent("\(presetSlug)-dark.png")
        case .light:
            return outputDir.appendingPathComponent("\(presetSlug)-light.png")
        case .dynamic:
            return outputDir.appendingPathComponent("\(presetSlug)-dynamic.heic")
        }
    }

    public var previewImageURL: URL {
        switch mode {
        case .dark, .dynamic:
            return outputDir.appendingPathComponent("\(presetSlug)-dark.png")
        case .light:
            return outputDir.appendingPathComponent("\(presetSlug)-light.png")
        }
    }

    public var expectedDepthMaskURL: URL {
        let base = previewImageURL
        let stem = base.deletingPathExtension().lastPathComponent
        return outputDir.appendingPathComponent("\(stem).depth-mask.png")
    }
}

public func buildMacwallsCLIArguments(for request: GenerationRequest) -> [String] {
    var args: [String] = []
    if request.mode == .dynamic {
        args.append("dynamic")
    } else {
        args.append(contentsOf: ["generate", "--variant", request.mode.rawValue])
    }

    args.append(contentsOf: [
        "--preset", request.presetSlug,
        "--palette", request.palette.rawValue,
        "--quality", request.quality.rawValue,
        "--grade", request.grade.rawValue,
        "--display", request.display.rawValue,
        "--upscaler", request.upscaler.rawValue,
        "--output-dir", request.outputDir.path,
        "--stepwise-dir", request.stepwiseDir.path,
    ])

    if request.mode != .dynamic && request.batchCount > 1 {
        args.append(contentsOf: ["--batch", String(request.batchCount)])
    }

    if let model = request.modelOverride?.trimmingCharacters(in: .whitespacesAndNewlines),
       !model.isEmpty,
       model != "auto" {
        args.append(contentsOf: ["--model", model])
    }

    let trimmed = request.extraPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty {
        args.append(contentsOf: ["--prompt", trimmed])
    }
    if let seed = request.seed {
        args.append(contentsOf: ["--seed", String(seed)])
    }
    if !request.menuBarSafe {
        args.append("--no-menu-bar-safe")
    }
    if request.depthMask {
        args.append("--depth-mask")
        if request.syncMyNotch {
            args.append("--sync-mynotch")
        }
    }
    if request.applyNow {
        args.append("--apply")
    }
    return args
}

public func sortedStepwiseImages(in directory: URL) -> [URL] {
    let fm = FileManager.default
    guard let items = try? fm.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: [.contentModificationDateKey],
        options: [.skipsHiddenFiles]
    ) else {
        return []
    }
    return items
        .filter { url in
            url.pathExtension.lowercased() == "png" &&
            !url.lastPathComponent.lowercased().contains("composite")
        }
        .sorted { lhs, rhs in
            let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if lDate != rDate {
                return lDate < rDate
            }
            return lhs.lastPathComponent < rhs.lastPathComponent
        }
}
