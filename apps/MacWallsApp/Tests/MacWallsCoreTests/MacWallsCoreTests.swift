import Foundation
import Testing
@testable import MacWallsCore

@Test
func testBuildGenerateArguments() {
    let req = GenerationRequest(
        presetSlug: "sequoia-prism",
        mode: .dark,
        display: .mbp14,
        upscaler: .auto,
        palette: .applePrism,
        quality: .studio,
        grade: .vivid,
        batchCount: 3,
        modelOverride: "z-image-turbo",
        extraPrompt: "film grain",
        seed: 4201,
        outputDir: URL(fileURLWithPath: "/tmp/out"),
        stepwiseDir: URL(fileURLWithPath: "/tmp/steps"),
        menuBarSafe: true,
        depthMask: true,
        syncMyNotch: true,
        applyNow: true
    )

    let args = buildMacwallsCLIArguments(for: req)
    #expect(args.first == "generate")
    #expect(args.contains("--variant"))
    #expect(args.contains("dark"))
    #expect(args.contains("--palette"))
    #expect(args.contains("apple-prism"))
    #expect(args.contains("--quality"))
    #expect(args.contains("studio"))
    #expect(args.contains("--grade"))
    #expect(args.contains("vivid"))
    #expect(args.contains("--batch"))
    #expect(args.contains("3"))
    #expect(args.contains("--model"))
    #expect(args.contains("z-image-turbo"))
    #expect(args.contains("--stepwise-dir"))
    #expect(args.contains("/tmp/steps"))
    #expect(args.contains("--depth-mask"))
    #expect(args.contains("--sync-mynotch"))
    #expect(args.contains("--apply"))
    #expect(req.finalOutputURL.lastPathComponent == "sequoia-prism-dark.png")
    #expect(req.expectedDepthMaskURL.lastPathComponent == "sequoia-prism-dark.depth-mask.png")
}

@Test
func testBuildDynamicArguments() {
    let req = GenerationRequest(
        presetSlug: "orbital-brutalism",
        mode: .dynamic,
        display: .mbp16,
        upscaler: .seedvr2,
        extraPrompt: "",
        seed: nil,
        outputDir: URL(fileURLWithPath: "/tmp/out"),
        stepwiseDir: URL(fileURLWithPath: "/tmp/steps"),
        menuBarSafe: false,
        applyNow: false
    )

    let args = buildMacwallsCLIArguments(for: req)
    #expect(args.first == "dynamic")
    #expect(args.contains("--no-menu-bar-safe"))
    #expect(!args.contains("--variant"))
    #expect(req.finalOutputURL.lastPathComponent == "orbital-brutalism-dynamic.heic")
}

@Test
func testSortedStepwiseImagesOrdersPNGs() throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let a = tempDir.appendingPathComponent("step_1.png")
    let b = tempDir.appendingPathComponent("step_2.png")
    let comp = tempDir.appendingPathComponent("seed_42_composite.png")
    let txt = tempDir.appendingPathComponent("ignore.txt")
    try Data("a".utf8).write(to: a)
    Thread.sleep(forTimeInterval: 0.02)
    try Data("b".utf8).write(to: b)
    Thread.sleep(forTimeInterval: 0.02)
    try Data("comp".utf8).write(to: comp)
    try Data("c".utf8).write(to: txt)

    let sorted = sortedStepwiseImages(in: tempDir)
    #expect(sorted.map(\.lastPathComponent) == ["step_1.png", "step_2.png"])
}
