from pathlib import Path

from PIL import Image

from macwalls.upscaler import DISPLAY_P3_ICC_PATH, build_external_upscaler_command, choose_upscaler, upscale_and_fit


def test_build_seedvr2_command_uses_low_ram_and_quantize(tmp_path: Path) -> None:
    cmd = build_external_upscaler_command(
        backend="seedvr2",
        input_path=tmp_path / "raw.png",
        intermediate_path=tmp_path / "up.png",
    )
    assert cmd[0] == "mflux-upscale-seedvr2"
    assert "--quantize" in cmd
    assert "4" in cmd
    assert "--low-ram" in cmd


def test_choose_upscaler_falls_back_to_pillow_when_binary_missing(monkeypatch) -> None:
    monkeypatch.setattr("macwalls.upscaler.shutil.which", lambda _name: None)
    assert choose_upscaler("auto", "seedvr2") == "pillow"
    assert choose_upscaler("auto", "realesrgan") == "pillow"
    assert choose_upscaler("pillow", "seedvr2") == "pillow"


def test_upscale_and_fit_exact_retina_dimensions_and_vignette(tmp_path: Path) -> None:
    src = tmp_path / "raw.png"
    out = tmp_path / "final.png"
    Image.new("RGB", (1280, 832), (200, 200, 200)).save(src)

    upscale_and_fit(
        input_path=src,
        output_path=out,
        target_width=3024,
        target_height=1964,
        upscaler="pillow",
        menu_bar_safe=True,
        apply_display_p3=True,
    )

    assert out.is_file()
    with Image.open(out) as result:
        assert result.size == (3024, 1964)
        top_pixel = result.getpixel((1500, 0))
        mid_pixel = result.getpixel((1500, 1000))
        # Top menu bar edge should be slightly darker than the mid-frame bright gray.
        assert sum(top_pixel) < sum(mid_pixel)
        if DISPLAY_P3_ICC_PATH.is_file():
            assert result.info.get("icc_profile")
