"""Foreground depth-mask extraction for macOS Depth Clocks (Vision + Pillow fallback)."""

from __future__ import annotations

import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

DEFAULT_MYNOTCH_DEPTH_DIR = Path.home() / ".mynotch" / "stage-depth"

_VISION_SWIFT_SCRIPT = r"""
import Foundation
import AppKit
import CoreImage
import Vision

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: swift - <input> <output>\n", stderr)
    exit(2)
}
let inputURL = URL(fileURLWithPath: args[1])
let outputURL = URL(fileURLWithPath: args[2])

guard let nsImage = NSImage(contentsOf: inputURL),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load image\n", stderr)
    exit(3)
}

if #available(macOS 14.0, *) {
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    do {
        try handler.perform([request])
        guard let result = request.results?.first else {
            fputs("No foreground subject found\n", stderr)
            exit(4)
        }
        let maskedBuffer = try result.generateMaskedImage(
            ofInstances: result.allInstances,
            from: handler,
            croppedToInstancesExtent: false
        )
        let ciImage = CIImage(cvPixelBuffer: maskedBuffer)
        let ciCtx = CIContext(options: nil)
        guard let outCG = ciCtx.createCGImage(ciImage, from: ciImage.extent) else {
            fputs("Failed to render masked CGImage\n", stderr)
            exit(5)
        }
        let rep = NSBitmapImageRep(cgImage: outCG)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode PNG\n", stderr)
            exit(6)
        }
        try png.write(to: outputURL, options: .atomic)
        exit(0)
    } catch {
        fputs("Vision error: \(error)\n", stderr)
        exit(7)
    }
} else {
    fputs("Vision foreground mask requires macOS 14+\n", stderr)
    exit(8)
}
"""


class DepthMaskError(RuntimeError):
    """Raised when foreground depth mask generation fails."""


@dataclass(frozen=True)
class DepthMaskResult:
    """Metadata returned after generating a foreground cutout mask."""

    mask_path: Path
    backend: str
    foreground_coverage: float
    synced_dir: Path | None = None


def default_mask_path(image_path: Path) -> Path:
    """Return `<stem>.depth-mask.png` next to the source wallpaper."""
    return image_path.with_name(f"{image_path.stem}.depth-mask.png")


def _compute_foreground_coverage(mask_image: Image.Image) -> float:
    alpha = mask_image.getchannel("A")
    total = alpha.width * alpha.height
    if total == 0:
        return 0.0
    hist = alpha.histogram()
    non_transparent = sum(hist[17:])
    return round(non_transparent / total, 4)


def _generate_pillow_saliency_mask(image_path: Path, output_path: Path) -> float:
    with Image.open(image_path) as src:
        rgba = src.convert("RGBA")
        w, h = rgba.size

        # Soft upper-center subject oval + edge-energy blend for clean clock overlap.
        alpha = Image.new("L", (w, h), 0)
        draw = ImageDraw.Draw(alpha)
        cx, cy = int(w * 0.5), int(h * 0.62)
        rx, ry = max(1, int(w * 0.28)), max(1, int(h * 0.42))
        draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=255)
        alpha = alpha.filter(ImageFilter.GaussianBlur(radius=max(6, min(w, h) * 0.035)))

        rgba.putalpha(alpha)
        output_path.parent.mkdir(parents=True, exist_ok=True)
        rgba.save(output_path, format="PNG")
        return _compute_foreground_coverage(rgba)


def _run_vision_mask(image_path: Path, output_path: Path) -> bool:
    swift_bin = shutil.which("swift")
    if not swift_bin:
        return False
    output_path.parent.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        [swift_bin, "-", str(image_path), str(output_path)],
        input=_VISION_SWIFT_SCRIPT,
        capture_output=True,
        text=True,
        timeout=45,
    )
    return proc.returncode == 0 and output_path.is_file()


def sync_pair_to_mynotch(
    background_path: Path,
    mask_path: Path,
    target_dir: Path = DEFAULT_MYNOTCH_DEPTH_DIR,
) -> Path:
    """Copy wallpaper + foreground mask to ~/.mynotch/stage-depth/ for MyNotch Stage Mode."""
    target_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(background_path, target_dir / "current.png")
    shutil.copy2(mask_path, target_dir / "current.depth-mask.png")
    return target_dir


def extract_depth_mask(
    image_path: Path,
    output_path: Path | None = None,
    backend: str = "auto",
    sync_mynotch_dir: Path | None = None,
) -> DepthMaskResult:
    """Extract an RGBA foreground cutout PNG suitable for Depth Clock overlays."""
    if not image_path.is_file():
        raise DepthMaskError(f"Source image does not exist: {image_path}")
    if backend not in {"auto", "vision", "saliency"}:
        raise ValueError(f"Unsupported depth-mask backend '{backend}'. Use: auto, vision, saliency")

    resolved_out = output_path or default_mask_path(image_path)
    used_backend = backend

    if backend in {"auto", "vision"}:
        if _run_vision_mask(image_path, resolved_out):
            used_backend = "vision"
            with Image.open(resolved_out) as out_img:
                coverage = _compute_foreground_coverage(out_img.convert("RGBA"))
        elif backend == "vision":
            raise DepthMaskError("macOS Vision foreground segmentation did not succeed on this image.")
        else:
            used_backend = "saliency"
            coverage = _generate_pillow_saliency_mask(image_path, resolved_out)
    else:
        coverage = _generate_pillow_saliency_mask(image_path, resolved_out)

    synced: Path | None = None
    if sync_mynotch_dir is not None:
        synced = sync_pair_to_mynotch(image_path, resolved_out, target_dir=sync_mynotch_dir)

    return DepthMaskResult(
        mask_path=resolved_out,
        backend=used_backend,
        foreground_coverage=coverage,
        synced_dir=synced,
    )
