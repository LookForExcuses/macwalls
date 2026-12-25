"""Retina upscaling, studio color grading, Menu Bar framing, and Display P3 ICC."""

from __future__ import annotations

import math
import shutil
from pathlib import Path

from PIL import Image, ImageChops, ImageEnhance, ImageFilter, ImageOps

from macwalls.generator import stream_subprocess

DISPLAY_P3_ICC_PATH = Path("/System/Library/ColorSync/Profiles/Display P3.icc")
COLOR_GRADES = ("vivid", "natural", "raw")

_BAYER_4X4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


class UpscaleError(RuntimeError):
    """Raised when image upscaling fails."""


def choose_upscaler(requested: str, preferred: str) -> str:
    """Resolve 'auto' upscaler to an available backend, falling back to pillow."""
    chosen = preferred if requested == "auto" else requested
    if chosen == "seedvr2" and not shutil.which("mflux-upscale-seedvr2"):
        return "pillow"
    if chosen == "realesrgan" and not shutil.which("realesrgan-ncnn-vulkan"):
        return "pillow"
    if chosen not in {"pillow", "seedvr2", "realesrgan"}:
        raise ValueError(f"Unsupported upscaler '{requested}'. Use: auto, pillow, seedvr2, realesrgan")
    return chosen


def _build_s_curve_lut(strength: float) -> list[int]:
    return [
        max(0, min(255, round(((i / 255.0) - strength * math.sin(2.0 * math.pi * (i / 255.0))) * 255.0)))
        for i in range(256)
    ]


def _build_vibrance_lut(boost: float) -> list[int]:
    out: list[int] = []
    for i in range(256):
        t = i / 255.0
        # Boost muted mid-tones cleanly while protecting already saturated neon tones.
        v = t + boost * t * ((1.0 - t) ** 1.15)
        out.append(max(0, min(255, round(v * 255.0))))
    return out


def _apply_ordered_deband(image: Image.Image) -> Image.Image:
    """Apply subtle +/-1 RGB Bayer dithering to smooth gradients against 8-bit banding."""
    width, height = image.size
    tile_size = 64
    pos_tile = Image.new("RGB", (tile_size, tile_size), (0, 0, 0))
    neg_tile = Image.new("RGB", (tile_size, tile_size), (0, 0, 0))
    pos_px = pos_tile.load()
    neg_px = neg_tile.load()
    for y in range(tile_size):
        row = _BAYER_4X4[y & 3]
        for x in range(tile_size):
            val = row[x & 3]
            if val <= 3:
                pos_px[x, y] = (1, 1, 1)
            elif val >= 12:
                neg_px[x, y] = (1, 1, 1)

    pos_mask = Image.new("RGB", (width, height), (0, 0, 0))
    neg_mask = Image.new("RGB", (width, height), (0, 0, 0))
    for y in range(0, height, tile_size):
        for x in range(0, width, tile_size):
            pos_mask.paste(pos_tile, (x, y))
            neg_mask.paste(neg_tile, (x, y))

    out = ImageChops.add(image, pos_mask)
    return ImageChops.subtract(out, neg_mask)


def apply_studio_color_grade(image: Image.Image, grade: str = "vivid") -> Image.Image:
    """Apply studio contrast curve, midtone vibrance, and gradient debanding."""
    if grade not in COLOR_GRADES:
        raise ValueError(f"Unsupported color grade '{grade}'. Use: {', '.join(COLOR_GRADES)}")
    rgb = image.convert("RGB")
    if grade == "raw":
        return rgb

    curve_strength = 0.036 if grade == "vivid" else 0.018
    rgb = rgb.point(_build_s_curve_lut(curve_strength) * 3)

    if grade == "vivid":
        h, s, v = rgb.convert("HSV").split()
        s = s.point(_build_vibrance_lut(0.28))
        rgb = Image.merge("HSV", (h, s, v)).convert("RGB")
        rgb = ImageEnhance.Contrast(rgb).enhance(1.04)

    return _apply_ordered_deband(rgb)


def apply_menu_bar_vignette(
    image: Image.Image,
    strip_ratio: float = 0.045,
    max_alpha: int = 80,
    variant: str = "dark",
) -> Image.Image:
    """Apply a subtle top gradient so macOS Menu Bar labels and Notch stay clean."""
    width, height = image.size
    strip_height = max(1, int(height * strip_ratio))
    rgba = image.convert("RGBA")

    # Skip dark band on light wallpapers so sunlit skies and pearl textures remain clean.
    is_light = variant.lower() == "light"
    rgb_fill = (248, 250, 252) if is_light else (8, 10, 14)
    effective_alpha = 20 if is_light else max_alpha

    # Build a 1px-wide vertical gradient strip and resize horizontally for speed.
    gradient = Image.new("RGBA", (1, strip_height), (0, 0, 0, 0))
    pixels = gradient.load()
    for y in range(strip_height):
        alpha = int(effective_alpha * (1.0 - (y / strip_height)) ** 1.4)
        pixels[0, y] = (*rgb_fill, alpha)
    top_band = gradient.resize((width, strip_height), Image.Resampling.BILINEAR)

    overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    overlay.paste(top_band, (0, 0))
    composited = Image.alpha_composite(rgba, overlay)
    return composited.convert("RGB")


def build_external_upscaler_command(
    backend: str,
    input_path: Path,
    intermediate_path: Path,
    quantize: int = 4,
    low_ram: bool = True,
) -> list[str]:
    """Build CLI command for an external AI upscaling backend."""
    if backend == "seedvr2":
        cmd = [
            "mflux-upscale-seedvr2",
            "--image-path",
            str(input_path),
            "--output",
            str(intermediate_path),
            "--quantize",
            str(quantize),
        ]
        if low_ram:
            cmd.append("--low-ram")
        return cmd
    if backend == "realesrgan":
        return [
            "realesrgan-ncnn-vulkan",
            "-i",
            str(input_path),
            "-o",
            str(intermediate_path),
            "-n",
            "realesrgan-x4plus",
        ]
    return []


def _run_external_upscaler(
    backend: str,
    input_path: Path,
    intermediate_path: Path,
    quantize: int = 4,
    low_ram: bool = True,
) -> Path:
    cmd = build_external_upscaler_command(
        backend=backend,
        input_path=input_path,
        intermediate_path=intermediate_path,
        quantize=quantize,
        low_ram=low_ram,
    )
    if not cmd:
        return input_path

    if intermediate_path.exists():
        intermediate_path.unlink()

    stream_subprocess(cmd, UpscaleError)
    if not intermediate_path.is_file():
        raise UpscaleError(f"{backend} finished without creating {intermediate_path}")
    return intermediate_path


def upscale_and_fit(
    input_path: Path,
    output_path: Path,
    target_width: int,
    target_height: int,
    upscaler: str = "pillow",
    menu_bar_safe: bool = True,
    apply_display_p3: bool = True,
    grade: str = "vivid",
    variant: str = "dark",
) -> Path:
    """Upscale a generated image to exact Mac Retina dimensions and polish for macOS."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    intermediate_path = output_path.with_name(f".{output_path.stem}.upscaled.png")
    source_for_fit = _run_external_upscaler(upscaler, input_path, intermediate_path)

    try:
        with Image.open(source_for_fit) as img:
            rgb = img.convert("RGB")
            fitted = ImageOps.fit(
                rgb,
                (target_width, target_height),
                method=Image.Resampling.LANCZOS,
                centering=(0.5, 0.5),
            )
            if upscaler == "pillow":
                fitted = fitted.filter(ImageFilter.UnsharpMask(radius=1.1, percent=72, threshold=2))
            fitted = apply_studio_color_grade(fitted, grade=grade)
            if menu_bar_safe:
                fitted = apply_menu_bar_vignette(fitted, variant=variant)

            save_kwargs: dict[str, object] = {"format": "PNG", "optimize": True}
            if apply_display_p3 and DISPLAY_P3_ICC_PATH.is_file():
                save_kwargs["icc_profile"] = DISPLAY_P3_ICC_PATH.read_bytes()

            fitted.save(output_path, **save_kwargs)
    finally:
        if intermediate_path.exists():
            intermediate_path.unlink(missing_ok=True)

    return output_path
