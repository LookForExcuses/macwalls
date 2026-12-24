"""Apply generated wallpapers across all macOS Desktops/Spaces."""

from __future__ import annotations

import subprocess
from pathlib import Path


class WallpaperApplyError(RuntimeError):
    """Raised when macOS fails to apply the desktop wallpaper."""


def build_osascript_command(image_path: Path) -> list[str]:
    """Build an osascript command that sets the picture on every desktop."""
    resolved = str(image_path.resolve()).replace("\\", "\\\\").replace('"', '\\"')
    script = f'tell application "System Events" to tell every desktop to set picture to POSIX file "{resolved}"'
    return ["osascript", "-e", script]


def set_macos_wallpaper(image_path: Path) -> None:
    """Apply the specified image across all macOS desktops."""
    if not image_path.is_file():
        raise WallpaperApplyError(f"Wallpaper file does not exist: {image_path}")

    cmd = build_osascript_command(image_path)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip() or "unknown error"
        raise WallpaperApplyError(f"Failed to set macOS wallpaper: {detail}")
