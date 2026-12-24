"""Local Apple Silicon image generation backend powered by mflux."""

from __future__ import annotations

import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path


class GenerationError(RuntimeError):
    """Raised when local image generation cannot execute."""


def select_mflux_executable(model: str) -> str:
    """Pick the right mflux CLI binary for the requested model family."""
    lowered = model.lower()
    if "flux2" in lowered:
        return "mflux-generate-flux2"
    if "flux3" in lowered:
        return "mflux-generate-flux3"
    if "z-image-turbo" in lowered:
        return "mflux-generate-z-image-turbo"
    if "z-image" in lowered:
        return "mflux-generate-z-image"
    return "mflux-generate"


@dataclass(frozen=True)
class GenerationPlan:
    """All parameters required for a reproducible local generation run."""

    model: str
    prompt: str
    quantize: int
    steps: int
    seed: int
    base_width: int
    base_height: int
    raw_output_path: Path
    low_ram: bool = False
    stepwise_dir: Path | None = None

    def build_command(self) -> list[str]:
        """Return the exact mflux CLI invocation for the chosen model."""
        cmd = [
            select_mflux_executable(self.model),
            "--model",
            self.model,
            "--prompt",
            self.prompt,
            "--quantize",
            str(self.quantize),
            "--steps",
            str(self.steps),
            "--seed",
            str(self.seed),
            "--width",
            str(self.base_width),
            "--height",
            str(self.base_height),
            "--output",
            str(self.raw_output_path),
        ]
        if self.low_ram:
            cmd.append("--low-ram")
        if self.stepwise_dir is not None:
            cmd.extend(["--stepwise-image-output-dir", str(self.stepwise_dir)])
        return cmd


def run_generation(plan: GenerationPlan, dry_run: bool = False) -> list[str]:
    """Execute the mflux CLI locally or return the planned command in dry-run mode."""
    cmd = plan.build_command()
    if dry_run:
        return cmd

    executable = cmd[0]
    if not shutil.which(executable):
        raise GenerationError(
            f"{executable} is not installed. Install local MLX generation with:\n"
            "  uv tool install --upgrade mflux\n"
            "or inside this project:\n"
            "  uv sync --extra mlx"
        )

    plan.raw_output_path.parent.mkdir(parents=True, exist_ok=True)
    # mflux avoids overwriting existing files by appending _1/_2; remove stale raw file first.
    if plan.raw_output_path.exists():
        plan.raw_output_path.unlink()
    if plan.stepwise_dir is not None:
        plan.stepwise_dir.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip() or "unknown error"
        raise GenerationError(f"{executable} failed ({result.returncode}): {detail}")
    if not plan.raw_output_path.is_file():
        raise GenerationError(f"Expected output file was not created: {plan.raw_output_path}")
    return cmd
