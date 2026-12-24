"""Build macOS dynamic .heic (Light/Dark appearance) wallpapers via wallpapper."""

from __future__ import annotations

import json
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class DynamicBuildResult:
    """Outcome of building a macOS dynamic .heic wallpaper."""

    manifest_path: Path
    output_heic: Path
    built: bool
    message: str


def build_wallpapper_manifest(dark_image: Path, light_image: Path) -> list[dict[str, object]]:
    """Build a wallpapper-compatible Appearance JSON manifest."""
    return [
        {
            "fileName": light_image.name,
            "isPrimary": True,
            "isForLight": True,
        },
        {
            "fileName": dark_image.name,
            "isPrimary": False,
            "isForDark": True,
        },
    ]


def create_dynamic_heic(
    dark_image: Path,
    light_image: Path,
    output_heic: Path,
    dry_run: bool = False,
) -> DynamicBuildResult:
    """Write wallpapper JSON manifest and compile .heic if wallpapper is installed."""
    output_heic.parent.mkdir(parents=True, exist_ok=True)
    manifest_path = output_heic.with_suffix(".wallpaper.json")
    manifest = build_wallpapper_manifest(dark_image=dark_image, light_image=light_image)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    if dry_run:
        return DynamicBuildResult(
            manifest_path=manifest_path,
            output_heic=output_heic,
            built=False,
            message=f"Dry run: wrote manifest to {manifest_path}",
        )

    if not shutil.which("wallpapper"):
        return DynamicBuildResult(
            manifest_path=manifest_path,
            output_heic=output_heic,
            built=False,
            message=(
                "wallpapper is not installed; saved manifest only. Install with:\n"
                "  brew tap mczachurski/wallpapper && brew install wallpapper\n"
                f"Then run: wallpapper -i {manifest_path} -o {output_heic}"
            ),
        )

    result = subprocess.run(
        ["wallpapper", "-i", str(manifest_path), "-o", str(output_heic)],
        cwd=output_heic.parent,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0 or not output_heic.is_file():
        detail = result.stderr.strip() or result.stdout.strip() or "unknown error"
        return DynamicBuildResult(
            manifest_path=manifest_path,
            output_heic=output_heic,
            built=False,
            message=f"wallpapper failed ({result.returncode}): {detail}",
        )

    return DynamicBuildResult(
        manifest_path=manifest_path,
        output_heic=output_heic,
        built=True,
        message=f"Built dynamic HEIC wallpaper: {output_heic}",
    )
