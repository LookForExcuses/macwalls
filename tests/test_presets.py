import pytest

from macwalls.presets import (
    PresetError,
    compose_negative_prompt,
    compose_prompt,
    get_preset,
    list_presets,
)


def test_bundled_presets_load_cleanly() -> None:
    presets = list_presets()
    slugs = {preset.slug for preset in presets}
    assert {
        "futuristic-titanium",
        "orbital-brutalism",
        "braun-2099",
        "cyber-zen-obsidian",
        "aurora-neural-grid",
        "sequoia-prism",
        "sonoma-golden-ridge",
        "monterey-silk",
        "tahoe-refraction",
        "bioluminescent-abyss",
    }.issubset(slugs)

    for preset in presets:
        assert "dark" in preset.variants
        assert "light" in preset.variants
        assert preset.recommended_seed > 0


def test_compose_prompt_includes_variant_palette_and_menu_bar_hint() -> None:
    preset = get_preset("sequoia-prism")
    prompt = compose_prompt(
        preset,
        variant="dark",
        extra_prompt="subtle film grain",
        palette="apple-prism",
    )
    assert "optical glass" in prompt
    assert "indigo" in prompt
    assert "coral" in prompt
    assert "uncluttered negative space across the upper frame" in prompt
    assert "subtle film grain" in prompt

    neg = compose_negative_prompt(preset)
    assert "watermark" in neg
    assert "muddy darks" in neg


def test_unknown_preset_raises() -> None:
    with pytest.raises(PresetError):
        get_preset("non-existent-preset")
