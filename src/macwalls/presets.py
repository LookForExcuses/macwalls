"""YAML preset discovery, color palettes, and prompt composition for Mac wallpapers."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import yaml


class PresetError(ValueError):
    """Raised when a preset file or variant cannot be loaded."""


PALETTE_MODIFIERS: dict[str, tuple[str, str]] = {
    "auto": ("Из пресета", ""),
    "apple-prism": (
        "Apple Prism (Кобальт + Коралл)",
        "vibrant saturated cobalt blue, electric cyan and warm coral sunset accents with rich chromatic glass refraction",
    ),
    "sonoma-sunset": (
        "Солнечный закат (Янтарь + Фиолет)",
        "rich golden amber, warm terracotta coral and deep twilight violet gradients with luminous horizon rim light",
    ),
    "emerald-gold": (
        "Изумруд и золото",
        "deep saturated emerald jade glass, teal ocean shadows and crisp brushed champagne gold caustic highlights",
    ),
    "monterey-violet": (
        "Ультрамарин и маджента",
        "deep royal indigo, vibrant orchid magenta and glowing amethyst purple studio lighting",
    ),
    "nordic-ice": (
        "Арктический циан",
        "crisp glacier cyan, luminous cerulean blue and clean pearlescent silver light",
    ),
}

DEFAULT_NEGATIVE_HINTS = (
    "text, watermark, signature, logo, UI frame, window chrome, status bar, "
    "muddy darks, flat washed out colors, banding, harsh noise, pixelated, low contrast"
)


@dataclass(frozen=True)
class Preset:
    """Structured wallpaper prompt preset."""

    slug: str
    name: str
    author: str
    category: str
    aspect: str
    menu_bar_safe: bool
    recommended_seed: int
    negative_hints: str
    base_prompt: str
    variants: dict[str, dict[str, str]]
    source_path: Path


def default_presets_dir() -> Path:
    """Locate the bundled presets directory relative to the package or repo root."""
    pkg_dir = Path(__file__).resolve().parent
    candidates = [
        pkg_dir.parent.parent / "presets",
        Path.cwd() / "presets",
    ]
    for candidate in candidates:
        if candidate.is_dir():
            return candidate
    return candidates[0]


def load_preset_file(path: Path) -> Preset:
    """Parse and validate a single YAML preset file."""
    try:
        raw = yaml.safe_load(path.read_text(encoding="utf-8"))
    except Exception as exc:
        raise PresetError(f"Failed to read preset {path}: {exc}") from exc

    if not isinstance(raw, dict):
        raise PresetError(f"Preset {path} must be a YAML mapping")

    required = ("name", "base_prompt", "variants")
    missing = [key for key in required if not raw.get(key)]
    if missing:
        raise PresetError(f"Preset {path} missing required fields: {', '.join(missing)}")

    variants = raw["variants"]
    if not isinstance(variants, dict) or not variants:
        raise PresetError(f"Preset {path} must define at least one variant")

    return Preset(
        slug=path.stem,
        name=str(raw["name"]).strip(),
        author=str(raw.get("author", "community")).strip(),
        category=str(raw.get("category", "futuristic")).strip(),
        aspect=str(raw.get("aspect", "16:10")).strip(),
        menu_bar_safe=bool(raw.get("menu_bar_safe", True)),
        recommended_seed=int(raw.get("recommended_seed", 42)),
        negative_hints=str(raw.get("negative_hints", "")).strip(),
        base_prompt=" ".join(str(raw["base_prompt"]).split()),
        variants=variants,
        source_path=path,
    )


def list_presets(presets_dir: Path | None = None) -> list[Preset]:
    """Load all YAML presets sorted by slug."""
    directory = presets_dir or default_presets_dir()
    if not directory.is_dir():
        return []
    files = sorted([*directory.glob("*.yaml"), *directory.glob("*.yml")])
    return [load_preset_file(file) for file in files]


def get_preset(slug: str, presets_dir: Path | None = None) -> Preset:
    """Fetch a single preset by slug or raise PresetError."""
    directory = presets_dir or default_presets_dir()
    for ext in (".yaml", ".yml"):
        candidate = directory / f"{slug}{ext}"
        if candidate.is_file():
            return load_preset_file(candidate)
    available = ", ".join(p.slug for p in list_presets(directory)) or "none"
    raise PresetError(f"Unknown preset '{slug}'. Available presets: {available}")


def compose_prompt(
    preset: Preset,
    variant: str = "dark",
    extra_prompt: str | None = None,
    palette: str = "auto",
) -> str:
    """Combine base prompt, variant lighting, palette mood, and optional modifiers."""
    if variant not in preset.variants:
        available = ", ".join(preset.variants.keys())
        raise PresetError(f"Preset '{preset.slug}' has no variant '{variant}'. Available: {available}")
    if palette not in PALETTE_MODIFIERS:
        available = ", ".join(PALETTE_MODIFIERS.keys())
        raise PresetError(f"Unknown palette '{palette}'. Available: {available}")

    variant_data = preset.variants[variant]
    parts = [preset.base_prompt]
    lighting = str(variant_data.get("lighting", "")).strip()
    if lighting:
        parts.append(lighting)
    palette_prompt = PALETTE_MODIFIERS[palette][1]
    if palette_prompt:
        parts.append(palette_prompt)
    if preset.menu_bar_safe:
        parts.append("calm smooth uncluttered negative space across the upper frame")
    if extra_prompt:
        parts.append(extra_prompt.strip())
    return ", ".join(parts)


def compose_negative_prompt(preset: Preset | None = None, extra_negative: str | None = None) -> str:
    """Merge preset negative hints with baseline anti-artifact guidance."""
    chunks: list[str] = []
    if preset and preset.negative_hints:
        chunks.append(preset.negative_hints.strip())
    chunks.append(DEFAULT_NEGATIVE_HINTS)
    if extra_negative and extra_negative.strip():
        chunks.append(extra_negative.strip())

    seen: set[str] = set()
    unique_tokens: list[str] = []
    for chunk in chunks:
        for token in (part.strip() for part in chunk.split(",")):
            lowered = token.lower()
            if token and lowered not in seen:
                seen.add(lowered)
                unique_tokens.append(token)
    return ", ".join(unique_tokens)
