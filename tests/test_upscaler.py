from pathlib import Path

from PIL import Image

from macwalls.upscaler import (
    DISPLAY_P3_ICC_PATH,
    apply_studio_color_grade,
    build_external_upscaler_command,
    choose_upscaler,
    upscale_and_fit,
)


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


def test_studio_color_grade_boosts_vibrance_without_clipping_neutral_black() -> None:
    black = Image.new("RGB", (8, 8), (0, 0, 0))
    graded_black = apply_studio_color_grade(black, grade="vivid")
    assert graded_black.getpixel((0, 0))[0] <= 2

    muted = Image.new("RGB", (8, 8), (85, 120, 175))
    graded_muted = apply_studio_color_grade(muted, grade="vivid")
    px = graded_muted.getpixel((2, 2))
    # Blue channel dominance increases subtly due to midtone vibrance lift.
    assert (px[2] - px[0]) >= (175 - 85)


def test_upscale_and_fit_exact_retina_dimensions_and_vignette(tmp_path: Path) -> None:
    src = tmp_path / "raw.png"
    out_dark = tmp_path / "final-dark.png"
    out_light = tmp_path / "final-light.png"
    Image.new("RGB", (1280, 832), (200, 200, 200)).save(src)

    upscale_and_fit(
        input_path=src,
        output_path=out_dark,
        target_width=3024,
        target_height=1964,
        upscaler="pillow",
        menu_bar_safe=True,
        apply_display_p3=True,
        variant="dark",
    )

    assert out_dark.is_file()
    with Image.open(out_dark) as result:
        assert result.size == (3024, 1964)
        top_pixel = result.getpixel((1500, 0))
        mid_pixel = result.getpixel((1500, 1000))
        assert sum(top_pixel) < sum(mid_pixel)
        if DISPLAY_P3_ICC_PATH.is_file():
            assert result.info.get("icc_profile")

    upscale_and_fit(
        input_path=src,
        output_path=out_light,
        target_width=3024,
        target_height=1964,
        upscaler="pillow",
        menu_bar_safe=True,
        apply_display_p3=True,
        variant="light",
    )
    with Image.open(out_light) as light_res:
        # Light variant must not smear black across top bar.
        assert sum(light_res.getpixel((1500, 0))) >= sum(light_res.getpixel((1500, 1000)))
