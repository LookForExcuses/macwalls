"""Local Apple Silicon image generation backend powered by mflux."""

from __future__ import annotations

import os
import shutil
import signal
import subprocess
import threading
from collections import deque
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


def stream_subprocess(cmd: list[str], error_cls: type[RuntimeError]) -> None:
    """Run a child CLI while streaming stdout/stderr live and forwarding SIGTERM."""
    env = {**os.environ, "PYTHONUNBUFFERED": "1"}
    proc = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
        env=env,
    )
    tail: deque[str] = deque(maxlen=25)
    in_main_thread = threading.current_thread() is threading.main_thread()
    prev_sigterm = signal.getsignal(signal.SIGTERM) if in_main_thread else None

    def _forward_sigterm(_signum: int, _frame: object) -> None:
        if proc.poll() is None:
            proc.terminate()
        raise SystemExit(143)

    if in_main_thread:
        signal.signal(signal.SIGTERM, _forward_sigterm)

    try:
        if proc.stdout is not None:
            for raw_line in proc.stdout:
                line = raw_line.replace("\r", "\n").strip()
                if line:
                    tail.append(line)
                    print(line, flush=True)
        returncode = proc.wait()
    except BaseException:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
        raise
    finally:
        if in_main_thread and prev_sigterm is not None:
            signal.signal(signal.SIGTERM, prev_sigterm)

    if returncode != 0:
        detail = "\n".join(tail) or "unknown error"
        raise error_cls(f"{cmd[0]} failed ({returncode}): {detail}")


def supports_negative_prompt(model: str) -> bool:
    """Return True only for mflux model families that accept --negative-prompt."""
    lowered = model.lower()
    return not any(token in lowered for token in ("flux2", "flux3", "ideogram", "sensenova"))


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
    negative_prompt: str | None = None
    guidance: float | None = None
    low_ram: bool = False
    vae_tiling: bool = False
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
        if self.negative_prompt and supports_negative_prompt(self.model):
            cmd.extend(["--negative-prompt", self.negative_prompt])
        if self.guidance is not None:
            cmd.extend(["--guidance", str(self.guidance)])
        if self.low_ram:
            cmd.append("--low-ram")
        elif self.vae_tiling:
            cmd.append("--vae-tiling")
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

    stream_subprocess(cmd, GenerationError)
    if not plan.raw_output_path.is_file():
        raise GenerationError(f"Expected output file was not created: {plan.raw_output_path}")
    return cmd
