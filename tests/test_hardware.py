from macwalls.hardware import (
    compute_base_size,
    parse_display_resolution,
    resolve_target_resolution,
    select_hardware_profile,
)


def test_parse_display_resolution_retina() -> None:
    sample = """
    Graphics/Displays:
      Displays:
        Color LCD:
          Display Type: Built-in Liquid Retina XDR Display
          Resolution: 3024 x 1964 Retina
    """
    assert parse_display_resolution(sample) == (3024, 1964)


def test_compute_base_size_multiples_of_16() -> None:
    w, h = compute_base_size(3024, 1964, long_edge=1280)
    assert w % 16 == 0
    assert h % 16 == 0
    assert w == 1280
    assert h == 832


def test_select_hardware_profile_tiers() -> None:
    compact = select_hardware_profile(display="mbp14", memory_gb=18)
    assert compact.tier == "compact"
    assert compact.quantize == 4
    assert compact.low_ram is True
    assert compact.model == "flux2-klein-4b"
    assert compact.target_width == 3024
    assert compact.target_height == 1964

    balanced = select_hardware_profile(display="mbp16", memory_gb=24)
    assert balanced.tier == "balanced"
    assert balanced.quantize == 8
    assert balanced.preferred_upscaler == "realesrgan"
    assert balanced.steps == 8

    fast_compact = select_hardware_profile(display="mbp14", memory_gb=18, quality="fast")
    assert fast_compact.steps == 4
    assert fast_compact.base_width == 1280

    z_studio = select_hardware_profile(display="mbp14", memory_gb=18, model_override="z-image-turbo")
    assert z_studio.steps == 9

    studio = select_hardware_profile(display="studio5k", memory_gb=64)
    assert studio.tier == "studio"
    assert studio.preferred_upscaler == "seedvr2"
    assert studio.target_width == 5120


def test_resolve_custom_resolution() -> None:
    assert resolve_target_resolution("3840x2400") == (3840, 2400)
