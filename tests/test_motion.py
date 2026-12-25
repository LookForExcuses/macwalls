from pathlib import Path

from PIL import Image
import pytest

from macwalls.cli import main
from macwalls.motion import MotionPlan, default_motion_path, render_motion_wallpaper


def _make_image(path: Path) -> None:
    Image.new("RGB", (128, 80), (14, 18, 26)).save(path, format="PNG")


def test_motion_plan_presets_build_valid_ffmpeg_commands(tmp_path: Path) -> None:
    src = tmp_path / "wall.png"
    out = tmp_path / "wall.motion.mp4"
    _make_image(src)

    for preset in ("drift", "zoom", "aurora"):
        plan = MotionPlan(source_image=src, output_mp4=out, preset=preset, duration_seconds=6.0, fps=30)
        cmd = plan.build_command()
        assert cmd[0] == "ffmpeg"
        assert str(src) in cmd
        assert str(out) in cmd
        assert "libx264" in cmd


def test_render_motion_wallpaper_dry_run_and_validation(tmp_path: Path) -> None:
    src = tmp_path / "wall.png"
    _make_image(src)

    cmd, out_path, synced = render_motion_wallpaper(src, preset="zoom", dry_run=True)
    assert out_path == default_motion_path(src)
    assert synced is None
    assert "zoompan=" in " ".join(cmd)

    with pytest.raises(ValueError):
        render_motion_wallpaper(src, preset="invalid-preset", dry_run=True)


def test_cli_motion_dry_run(tmp_path: Path, capsys) -> None:
    src = tmp_path / "hero.png"
    _make_image(src)

    code = main(["motion", str(src), "--preset", "aurora", "--duration", "8", "--fps", "60", "--dry-run"])
    assert code == 0
    out = capsys.readouterr().out
    assert "Dry-run motion command: ffmpeg" in out
    assert "hero.motion.mp4" in out
