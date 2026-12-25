"""Seamless loop video wallpaper generator for Mac Stage Mode & Lock Desk."""

from __future__ import annotations

import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

from macwalls.depth_mask import DEFAULT_MYNOTCH_DEPTH_DIR

MOTION_PRESETS = ("drift", "zoom", "aurora")


class MotionWallpaperError(RuntimeError):
    """Raised when generating a motion loop wallpaper fails."""


@dataclass(frozen=True)
class MotionPlan:
    """Parameters for creating a looping MP4 wallpaper from a static image."""

    source_image: Path
    output_mp4: Path
    preset: str = "drift"
    duration_seconds: float = 6.0
    fps: int = 30
    width: int = 1920
    height: int = 1200

    def filter_expression(self) -> str:
        total_frames = max(30, int(round(self.duration_seconds * self.fps)))
        if self.preset == "zoom":
            # Seamless sinusoidal breathing zoom in-out over one full cycle.
            return (
                f"scale={self.width * 2}:{self.height * 2}:force_original_aspect_ratio=increase,"
                f"crop={self.width * 2}:{self.height * 2},"
                f"zoompan=z='1.0+0.06*(1-cos(2*PI*on/{total_frames}))/2':"
                f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':"
                f"d=1:s={self.width}x{self.height}:fps={self.fps},format=yuv420p"
            )
        if self.preset == "aurora":
            # Gentle pan + subtle hue breathing for ambient displays.
            return (
                f"scale={self.width + 120}:{self.height + 80}:force_original_aspect_ratio=increase,"
                f"crop={self.width}:{self.height}:'60*(1+sin(2*PI*t/{self.duration_seconds}))/2':'40*(1+cos(2*PI*t/{self.duration_seconds}))/2',"
                f"hue=h='6*sin(2*PI*t/{self.duration_seconds})':s='1+0.06*sin(2*PI*t/{self.duration_seconds})',"
                f"format=yuv420p"
            )
        # Default 'drift': smooth lateral floating loop.
        return (
            f"scale={self.width + 140}:{self.height + 90}:force_original_aspect_ratio=increase,"
            f"crop={self.width}:{self.height}:'70*(1-cos(2*PI*t/{self.duration_seconds}))/2':'45*(1-cos(2*PI*t/{self.duration_seconds}))/2',"
            f"format=yuv420p"
        )

    def build_command(self) -> list[str]:
        return [
            "ffmpeg",
            "-y",
            "-loop",
            "1",
            "-i",
            str(self.source_image),
            "-t",
            f"{self.duration_seconds:.2f}",
            "-vf",
            self.filter_expression(),
            "-r",
            str(self.fps),
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            "-movflags",
            "+faststart",
            str(self.output_mp4),
        ]


def default_motion_path(image_path: Path) -> Path:
    """Return `<stem>.motion.mp4` beside the source image."""
    return image_path.with_name(f"{image_path.stem}.motion.mp4")


def sync_motion_to_mynotch(
    video_path: Path,
    target_dir: Path = DEFAULT_MYNOTCH_DEPTH_DIR,
) -> Path:
    """Copy looping motion wallpaper to ~/.mynotch/stage-depth/current-motion.mp4."""
    target_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(video_path, target_dir / "current-motion.mp4")
    return target_dir


def render_motion_wallpaper(
    image_path: Path,
    output_mp4: Path | None = None,
    preset: str = "drift",
    duration_seconds: float = 6.0,
    fps: int = 30,
    dry_run: bool = False,
    sync_mynotch_dir: Path | None = None,
) -> tuple[list[str], Path, Path | None]:
    """Build and optionally execute the ffmpeg motion-loop render command."""
    if not image_path.is_file():
        raise MotionWallpaperError(f"Source image does not exist: {image_path}")
    if preset not in MOTION_PRESETS:
        raise ValueError(f"Unsupported motion preset '{preset}'. Choose from: {', '.join(MOTION_PRESETS)}")

    out_path = output_mp4 or default_motion_path(image_path)
    plan = MotionPlan(
        source_image=image_path,
        output_mp4=out_path,
        preset=preset,
        duration_seconds=max(2.0, min(30.0, duration_seconds)),
        fps=max(15, min(60, fps)),
    )
    cmd = plan.build_command()
    if dry_run:
        return cmd, out_path, None

    if not shutil.which("ffmpeg"):
        raise MotionWallpaperError("ffmpeg is not installed. Install with: brew install ffmpeg")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0 or not out_path.is_file():
        detail = proc.stderr.strip() or proc.stdout.strip() or "unknown error"
        raise MotionWallpaperError(f"ffmpeg failed ({proc.returncode}): {detail}")

    synced: Path | None = None
    if sync_mynotch_dir is not None:
        synced = sync_motion_to_mynotch(out_path, target_dir=sync_mynotch_dir)
    return cmd, out_path, synced
