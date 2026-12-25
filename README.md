<div align="center">
  <img src="apps/MacWallsApp/Resources/AppIcon.png" alt="MacWalls Icon" width="128" />
  <h1>macwalls</h1>
  <p><strong>Local Apple Silicon (MLX) futuristic wallpaper generator, Retina upscaler, Depth Clock mask extractor, and native macOS studio app.</strong></p>
</div>

---

## Highlights

- **100% Local on Apple Silicon (`mflux` / MLX):** automatically selects quantization (`4-bit` / `8-bit`), base resolution, and steps for your Unified Memory tier (`compact ≤ 18 GiB`, `pro 24–32 GiB`, `studio 36+ GiB`).
- **Native macOS SwiftUI + Menu Bar App (`MacWalls.app`):** live stepwise denoising preview, Retina frame with optional Notch / Menu Bar / Dock chrome overlay, Depth Clock preview, seed randomizer, and one-click desktop application.
- **Retina-Exact Framing & Display P3:** auto-detects MacBook / Studio Display resolution (`3024×1964` MBP 14", `3456×2234` MBP 16", `2560×1664` MBA 13", `2880×1864` MBA 15", `5120×2880` Studio 5K), applies subtle top menu-bar vignette (`menu_bar_safe`), and embeds `/System/Library/ColorSync/Profiles/Display P3.icc`.
- **Dynamic Light/Dark `.heic`:** generates paired Light and Dark wallpapers from the same seed and compiles a native macOS `.heic` via `wallpapper` (with JSON manifest fallback).
- **Depth Clocks & `MyNotch` Sync:** extracts foreground RGBA cutout masks via Apple `Vision` (`VNGenerateForegroundInstanceMaskRequest`) on macOS 14+ (or Pillow saliency fallback) for Depth Clock layers and `~/.mynotch/stage-depth`.

---

## Curated Futuristic Presets

| Slug | Name | Category | Seed | Variants |
| --- | --- | --- | --- | --- |
| `futuristic-titanium` | Futuristic Liquid Titanium | `industrial` | `4201` | `dark`, `light` |
| `orbital-brutalism` | Orbital Brutalism | `architecture` | `7712` | `dark`, `light` |
| `braun-2099` | Braun 2099 | `minimal` | `2099` | `dark`, `light` |
| `cyber-zen-obsidian` | Cyber-Zen Obsidian | `abstract` | `9042` | `dark`, `light` |
| `aurora-neural-grid` | Aurora Neural Grid | `futuristic` | `5518` | `dark`, `light` |

---

## Installation

### Option A: Native macOS App (`.dmg` or build from source)

Download `MacWalls-0.1.1-arm64.dmg` from [GitHub Releases](https://github.com/LookForExcuses/macwalls/releases), or build locally (Swift 5.10+ / macOS 14+):

```bash
# Install Python CLI environment + local MLX backend
uv sync --extra dev
uv tool install --upgrade mflux

# Build MacWalls.app bundle & DMG
./apps/MacWallsApp/build-dmg.sh
open dist/MacWalls.app
```

### Option B: CLI / Homebrew

```bash
# Inspect Mac hardware, Retina target, and installed backends
uv run macwalls doctor

# Optional: dynamic .heic compiler & AI upscalers
brew tap mczachurski/wallpapper && brew install wallpapper
brew install realesrgan-ncnn-vulkan
```

*(A ready-to-use Homebrew formula template is also included in `Formula/macwalls.rb`.)*

---

## CLI Usage

```bash
# List bundled presets (or --json for tooling)
uv run macwalls presets

# Preview hardware plan without running inference
uv run macwalls generate --preset futuristic-titanium --variant dark --dry-run

# Generate, upscale to Retina Display P3, extract Depth Clock mask, and apply
uv run macwalls generate \
  --preset braun-2099 \
  --variant dark \
  --depth-mask \
  --stepwise-dir /tmp/macwalls-steps \
  --apply

# Generate Light + Dark dynamic .heic wallpaper
uv run macwalls dynamic --preset orbital-brutalism --apply

# Extract foreground Depth Clock mask from an existing wallpaper
uv run macwalls depth-mask ~/Pictures/MacWalls/braun-2099-dark.png --sync-mynotch
```

---

## Development & Tests

```bash
# Python test suite
uv run pytest -v

# Swift test suite (Command Line Tools or Xcode)
cd apps/MacWallsApp
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

## Contributing Presets

Add a YAML file in `presets/` following existing templates (`name`, `author`, `category`, `aspect`, `menu_bar_safe`, `recommended_seed`, `base_prompt`, `variants.dark`, `variants.light`) and open a Pull Request.

## License

MIT — see [LICENSE](LICENSE).
