"""Retina upscaling, Menu Bar safe framing, and Display P3 color tagging."""

from __future__ import annotations

import shutil
from pathlib import Path

from PIL import Image, ImageFilter, ImageOps

from macwalls.generator import stream_subprocess

DISPLAY_P3_ICC_PATH = Path("/System/Library/ColorSync/Profiles/Display P3.icc")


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


def apply_menu_bar_vignette(image: Image.Image, strip_ratio: float = 0.045, max_alpha: int = 85) -> Image.Image:
    """Apply a subtle top gradient so macOS Menu Bar labels and Notch stay clean."""
    width, height = image.size
    strip_height = max(1, int(height * strip_ratio))
    rgba = image.convert("RGBA")

    # Build a 1px-wide vertical gradient strip and resize horizontally for speed.
    gradient = Image.new("RGBA", (1, strip_height), (0, 0, 0, 0))
    pixels = gradient.load()
    for y in range(strip_height):
        alpha = int(max_alpha * (1.0 - (y / strip_height)) ** 1.4)
        pixels[0, y] = (8, 10, 14, alpha)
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
                fitted = fitted.filter(ImageFilter.UnsharpMask(radius=1.1, percent=65, threshold=2))
            if menu_bar_safe:
                fitted = apply_menu_bar_vignette(fitted)

            save_kwargs: dict[str, object] = {"format": "PNG", "optimize": True}
            if apply_display_p3 and DISPLAY_P3_ICC_PATH.is_file():
                save_kwargs["icc_profile"] = DISPLAY_P3_ICC_PATH.read_bytes()

            fitted.save(output_path, **save_kwargs)
    finally:
        if intermediate_path.exists():
            intermediate_path.unlink(missing_ok=True)

    return output_path
