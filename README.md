<div align="center">
  <img src="apps/MacWallsApp/Resources/AppIcon.png" alt="MacWalls Icon" width="128" />
  <h1>macwalls</h1>
  <p><strong>Local Apple Silicon (MLX) futuristic wallpaper generator, Retina upscaler, Motion Loop MP4 builder, Depth Clock mask extractor, and native macOS studio app.</strong></p>
</div>

<p align="center">
  <a href="https://github.com/LookForExcuses/macwalls/releases/latest"><img src="https://img.shields.io/badge/release-v0.2.0-F59E0B?style=flat-square&labelColor=0D1117" alt="Release v0.2.0"></a>
  <a href="https://github.com/LookForExcuses/macwalls/releases"><img src="https://img.shields.io/github/downloads/LookForExcuses/macwalls/total?style=flat-square&label=downloads&color=34D399&labelColor=0D1117" alt="GitHub Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-94A3B8?style=flat-square&labelColor=0D1117" alt="macOS 14+">
  <img src="https://img.shields.io/badge/arch-Apple_Silicon-94A3B8?style=flat-square&labelColor=0D1117" alt="Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-64748B?style=flat-square&labelColor=0D1117" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://t.me/aidevsecopsbot"><img src="https://img.shields.io/badge/Telegram-@aidevsecopsbot-26A5E4?style=flat-square&logo=telegram&logoColor=white&labelColor=0D1117" alt="Telegram"></a>
  <a href="https://x.com/ViceBuilder"><img src="https://img.shields.io/badge/X_(Twitter)-@ViceBuilder-F8FAFC?style=flat-square&logo=x&logoColor=white&labelColor=0D1117" alt="X @ViceBuilder"></a>
  <a href="https://www.youtube.com/@SynapseAIBlog"><img src="https://img.shields.io/badge/YouTube-SYNAPSE_%2F%2F_AI_%26_Web3-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube SYNAPSE"></a>
  <a href="https://www.youtube.com/@achtoesli-days"><img src="https://img.shields.io/badge/YouTube-%D0%A7%D1%82%D0%BE_%D0%95%D1%81%D0%BB%D0%B8%3F-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube Что Если?"></a>
  <a href="https://www.instagram.com/synapsai_dev/"><img src="https://img.shields.io/badge/Instagram-@synapsai__dev-E4405F?style=flat-square&logo=instagram&logoColor=white&labelColor=0D1117" alt="Instagram"></a>
</p>

---

## Highlights

- **100% Local on Apple Silicon (`mflux` / MLX):** automatically selects quantization (`4-bit` / `8-bit`), base resolution, and steps for your Unified Memory tier (`compact ≤ 18 GiB`, `pro 24–32 GiB`, `studio 36+ GiB`).
- **Native macOS SwiftUI + Menu Bar App (`MacWalls.app`):** live stepwise denoising preview, Retina frame with optional Notch / Menu Bar / Dock chrome overlay, Depth Clock preview, seed randomizer, and one-click desktop application.
- **Retina-Exact Framing & Display P3:** auto-detects MacBook / Studio Display resolution (`3024×1964` MBP 14", `3456×2234` MBP 16", `2560×1664` MBA 13", `2880×1864` MBA 15", `5120×2880` Studio 5K), applies subtle top menu-bar vignette (`menu_bar_safe`), and embeds `/System/Library/ColorSync/Profiles/Display P3.icc`.
- **Dynamic Light/Dark `.heic` & Motion Loop `.mp4`:** generates paired Light and Dark wallpapers from the same seed (`wallpapper`), or renders seamless looping `.mp4` motion wallpapers (`drift`, `zoom`, `aurora`) synced with `MyNotch` Stage Mode & Lock Desk.
- **Depth Clocks & `MyNotch` Sync:** extracts foreground RGBA cutout masks via Apple `Vision` (`VNGenerateForegroundInstanceMaskRequest`) on macOS 14+ (or Pillow saliency fallback) for Depth Clock layers and `~/.mynotch/stage-depth`.

---

## Curated Futuristic & Apple Studio Presets

| Slug | Name | Category | Seed | Variants |
| --- | --- | --- | --- | --- |
| `futuristic-titanium` | Futuristic Liquid Titanium | `industrial` | `4201` | `dark`, `light` |
| `orbital-brutalism` | Orbital Brutalism | `architecture` | `7712` | `dark`, `light` |
| `braun-2099` | Braun 2099 | `minimal` | `2099` | `dark`, `light` |
| `cyber-zen-obsidian` | Cyber-Zen Obsidian | `abstract` | `9042` | `dark`, `light` |
| `aurora-neural-grid` | Aurora Neural Grid | `futuristic` | `5518` | `dark`, `light` |
| `bioluminescent-abyss` | Bioluminescent Abyss | `futuristic` | `7349` | `dark`, `light` |
| `monterey-silk` | Monterey Ceramic Silk | `apple-studio` | `8824` | `dark`, `light` |
| `sequoia-prism` | Sequoia Liquid Prism | `apple-studio` | `6412` | `dark`, `light` |
| `sonoma-golden-ridge` | Sonoma Golden Ridge | `aerial-depth` | `3108` | `dark`, `light` |
| `tahoe-refraction` | Tahoe Optical Caustics | `apple-studio` | `5190` | `dark`, `light` |

---

## Installation

### Option A: Native macOS App (`.dmg` or build from source)

Download `MacWalls-0.2.0-arm64.dmg` from [GitHub Releases](https://github.com/LookForExcuses/macwalls/releases), or build locally (Swift 5.10+ / macOS 14+):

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

# Render a seamless 6s looping MP4 motion wallpaper for MyNotch Stage Mode & Lock Desk
uv run macwalls motion ~/Pictures/MacWalls/sequoia-prism-dark.png --preset drift --sync-mynotch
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

## Author & License

Built and maintained by **Oleg Gaponov** ([@LookForExcuses](https://github.com/LookForExcuses)) · [labsnotes.xyz](https://labsnotes.xyz) · [Telegram @aidevsecopsbot](https://t.me/aidevsecopsbot) · [X @ViceBuilder](https://x.com/ViceBuilder).

MIT — see [LICENSE](LICENSE).
