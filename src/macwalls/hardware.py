"""Apple Silicon hardware and Retina display detection for macOS."""

from __future__ import annotations

import platform
import re
import subprocess
from dataclasses import dataclass

DISPLAY_PROFILES: dict[str, tuple[int, int]] = {
    "mbp14": (3024, 1964),
    "mbp16": (3456, 2234),
    "mba13": (2560, 1664),
    "mba15": (2880, 1864),
    "studio5k": (5120, 2880),
    "xdr6k": (6016, 3384),
}

QUALITY_PROFILES = ("auto", "fast", "studio")

_RESOLUTION_RE = re.compile(r"Resolution:\s*(\d+)\s*x\s*(\d+)")


@dataclass(frozen=True)
class HardwareProfile:
    """Resolved Apple Silicon memory tier and display target."""

    memory_gb: int
    tier: str
    target_width: int
    target_height: int
    base_width: int
    base_height: int
    model: str
    quantize: int
    steps: int
    preferred_upscaler: str
    is_apple_silicon: bool
    low_ram: bool = False
    quality: str = "studio"


def detect_memory_gb() -> int:
    """Return total unified memory in GiB via sysctl, defaulting to 16 on error."""
    try:
        raw = subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True, timeout=3).strip()
        return max(1, round(int(raw) / (1024**3)))
    except Exception:
        return 16


def parse_display_resolution(profiler_output: str) -> tuple[int, int] | None:
    """Extract the first display pixel resolution from system_profiler output."""
    match = _RESOLUTION_RE.search(profiler_output)
    if not match:
        return None
    width, height = int(match.group(1)), int(match.group(2))
    if width <= 0 or height <= 0:
        return None
    return width, height


def detect_display_resolution() -> tuple[int, int]:
    """Detect the primary macOS display resolution, falling back to MBP 14-inch."""
    try:
        output = subprocess.check_output(
            ["system_profiler", "SPDisplaysDataType"],
            text=True,
            timeout=5,
            stderr=subprocess.DEVNULL,
        )
        parsed = parse_display_resolution(output)
        if parsed:
            return parsed
    except Exception:
        pass
    return DISPLAY_PROFILES["mbp14"]


def _round_to_16(value: float) -> int:
    return max(256, int(round(value / 16.0)) * 16)


def compute_base_size(target_width: int, target_height: int, long_edge: int) -> tuple[int, int]:
    """Compute diffusion base dimensions (multiples of 16) matching the display aspect ratio."""
    if target_width >= target_height:
        base_w = _round_to_16(long_edge)
        base_h = _round_to_16(base_w * (target_height / target_width))
    else:
        base_h = _round_to_16(long_edge)
        base_w = _round_to_16(base_h * (target_width / target_height))
    return base_w, base_h


def resolve_target_resolution(display: str) -> tuple[int, int]:
    """Resolve 'auto', a named Mac profile, or 'WxH' string into pixel dimensions."""
    if display == "auto":
        return detect_display_resolution()
    if display in DISPLAY_PROFILES:
        return DISPLAY_PROFILES[display]
    if "x" in display.lower():
        parts = display.lower().split("x", maxsplit=1)
        try:
            w, h = int(parts[0].strip()), int(parts[1].strip())
            if w > 0 and h > 0:
                return w, h
        except ValueError:
            pass
    valid = ", ".join(["auto", *DISPLAY_PROFILES.keys(), "WxH"])
    raise ValueError(f"Unsupported display target '{display}'. Choose from: {valid}")


def _default_steps_for_model(model: str, quality: str) -> int:
    if quality == "fast":
        return 4
    lowered = model.lower()
    if "z-image-turbo" in lowered:
        return 9
    if "dev" in lowered:
        return 16
    return 8


def select_hardware_profile(
    display: str = "auto",
    memory_gb: int | None = None,
    model_override: str | None = None,
    quantize_override: int | None = None,
    steps_override: int | None = None,
    quality: str = "auto",
) -> HardwareProfile:
    """Build a memory-safe generation profile tuned for the user's Mac."""
    if quality not in QUALITY_PROFILES:
        raise ValueError(f"Unsupported quality '{quality}'. Choose from: {', '.join(QUALITY_PROFILES)}")

    resolved_quality = "studio" if quality == "auto" else quality
    mem = memory_gb if memory_gb is not None else detect_memory_gb()
    target_w, target_h = resolve_target_resolution(display)
    arch = platform.machine().lower()

    if mem <= 18:
        tier = "compact"
        long_edge = 1280 if resolved_quality == "fast" else 1360
        quantize = 4
        model = "flux2-klein-4b"
        upscaler = "pillow"
        low_ram = True
    elif mem <= 32:
        tier = "balanced"
        long_edge = 1440 if resolved_quality == "fast" else 1536
        quantize = 8
        model = "schnell"
        upscaler = "realesrgan"
        low_ram = False
    else:
        tier = "studio"
        long_edge = 1536 if resolved_quality == "fast" else 1664
        quantize = 8
        model = "schnell"
        upscaler = "seedvr2"
        low_ram = False

    chosen_model = model_override or model
    default_steps = _default_steps_for_model(chosen_model, resolved_quality)
    base_w, base_h = compute_base_size(target_w, target_h, long_edge)

    return HardwareProfile(
        memory_gb=mem,
        tier=tier,
        target_width=target_w,
        target_height=target_h,
        base_width=base_w,
        base_height=base_h,
        model=chosen_model,
        quantize=quantize_override if quantize_override is not None else quantize,
        steps=steps_override if steps_override is not None else default_steps,
        preferred_upscaler=upscaler,
        is_apple_silicon=(arch == "arm64"),
        low_ram=low_ram,
        quality=resolved_quality,
    )
