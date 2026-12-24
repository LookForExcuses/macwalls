import pytest

from macwalls.presets import PresetError, compose_prompt, get_preset, list_presets


def test_bundled_presets_load_cleanly() -> None:
    presets = list_presets()
    slugs = {preset.slug for preset in presets}
    assert {
        "futuristic-titanium",
        "orbital-brutalism",
        "braun-2099",
        "cyber-zen-obsidian",
        "aurora-neural-grid",
    }.issubset(slugs)

    for preset in presets:
        assert "dark" in preset.variants
        assert "light" in preset.variants
        assert preset.recommended_seed > 0


def test_compose_prompt_includes_variant_and_menu_bar_hint() -> None:
    preset = get_preset("futuristic-titanium")
    prompt = compose_prompt(preset, variant="dark", extra_prompt="subtle film grain")
    assert "dark titanium" in prompt
    assert "midnight obsidian" in prompt
    assert "uncluttered negative space across the upper frame" in prompt
    assert "subtle film grain" in prompt


def test_unknown_preset_raises() -> None:
    with pytest.raises(PresetError):
        get_preset("non-existent-preset")
