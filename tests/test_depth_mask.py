from pathlib import Path

from PIL import Image

from macwalls.cli import main
from macwalls.depth_mask import default_mask_path, extract_depth_mask


def _make_sample_image(path: Path, size: tuple[int, int] = (160, 100)) -> None:
    img = Image.new("RGB", size, (18, 22, 30))
    img.save(path, format="PNG")


def test_extract_depth_mask_saliency_and_mynotch_sync(tmp_path: Path) -> None:
    src = tmp_path / "wallpaper.png"
    _make_sample_image(src)
    sync_dir = tmp_path / "mynotch-stage-depth"

    result = extract_depth_mask(src, backend="saliency", sync_mynotch_dir=sync_dir)
    assert result.mask_path == default_mask_path(src)
    assert result.mask_path.is_file()
    assert result.backend == "saliency"
    assert 0.10 < result.foreground_coverage < 0.70
    assert result.synced_dir == sync_dir
    assert (sync_dir / "current.png").is_file()
    assert (sync_dir / "current.depth-mask.png").is_file()

    with Image.open(result.mask_path) as mask_img:
        assert mask_img.mode == "RGBA"
        assert mask_img.size == (160, 100)


def test_cli_depth_mask_subcommand(tmp_path: Path, capsys) -> None:
    src = tmp_path / "scene.png"
    out_mask = tmp_path / "custom-mask.png"
    _make_sample_image(src)

    code = main(["depth-mask", str(src), "--output", str(out_mask), "--backend", "saliency"])
    assert code == 0
    assert out_mask.is_file()
    out = capsys.readouterr().out
    assert "Depth mask saved:" in out
    assert "backend=saliency" in out
