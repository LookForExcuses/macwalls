import json
from pathlib import Path

from macwalls.cli import main
from macwalls.generator import GenerationPlan, run_generation
from macwalls.wallpaper import build_osascript_command


def test_cli_presets_and_doctor(capsys) -> None:
    assert main(["presets"]) == 0
    out = capsys.readouterr().out
    assert "futuristic-titanium" in out

    assert main(["presets", "--json"]) == 0
    presets_json = json.loads(capsys.readouterr().out)
    assert any(item["slug"] == "futuristic-titanium" for item in presets_json)

    assert main(["doctor", "--display", "mbp14"]) == 0
    doc_out = capsys.readouterr().out
    assert "3024x1964" in doc_out

    assert main(["doctor", "--display", "mbp14", "--json"]) == 0
    doc_json = json.loads(capsys.readouterr().out)
    assert doc_json["target_width"] == 3024
    assert "tools" in doc_json


def test_cli_generate_dry_run(tmp_path: Path, capsys) -> None:
    step_dir = tmp_path / "steps"
    code = main(
        [
            "generate",
            "--preset",
            "braun-2099",
            "--variant",
            "dark",
            "--palette",
            "apple-prism",
            "--quality",
            "studio",
            "--batch",
            "3",
            "--display",
            "mbp16",
            "--output-dir",
            str(tmp_path),
            "--stepwise-dir",
            str(step_dir),
            "--dry-run",
        ]
    )
    assert code == 0
    out = capsys.readouterr().out
    assert "mflux-generate-flux2" in out
    assert "3456x2234" in out
    assert "--seed 2099" in out
    assert "--low-ram" in out
    assert "--negative-prompt" not in out
    assert "--stepwise-image-output-dir" in out
    assert "Batch count:   3" in out

    z_code = main(
        [
            "generate",
            "--preset",
            "sequoia-prism",
            "--model",
            "z-image-turbo",
            "--display",
            "mbp14",
            "--output-dir",
            str(tmp_path),
            "--dry-run",
        ]
    )
    assert z_code == 0
    z_out = capsys.readouterr().out
    assert "mflux-generate-z-image-turbo" in z_out
    assert "--negative-prompt" in z_out


def test_cli_dynamic_dry_run_writes_wallpapper_manifest(tmp_path: Path) -> None:
    heic_target = tmp_path / "orbital.heic"
    code = main(
        [
            "dynamic",
            "--preset",
            "orbital-brutalism",
            "--display",
            "mbp14",
            "--output-dir",
            str(tmp_path),
            "--output",
            str(heic_target),
            "--dry-run",
        ]
    )
    assert code == 0
    manifest_path = tmp_path / "orbital.wallpaper.json"
    assert manifest_path.is_file()
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert len(manifest) == 2
    assert manifest[0]["isForLight"] is True
    assert manifest[1]["isForDark"] is True


def test_build_osascript_command_escapes_quotes(tmp_path: Path) -> None:
    path = tmp_path / 'my "space" wall.png'
    cmd = build_osascript_command(path)
    assert cmd[0] == "osascript"
    assert '\\"space\\"' in cmd[2]


def test_run_generation_unlinks_stale_raw_file(tmp_path: Path, monkeypatch) -> None:
    raw = tmp_path / "braun-2099-dark.raw.png"
    raw.write_bytes(b"stale")
    saw_existing_before_run = []

    def fake_popen(cmd, stdout=None, stderr=None, text=True, bufsize=1, env=None):
        saw_existing_before_run.append(raw.exists())
        raw.write_bytes(b"fresh")

        class FakeProc:
            returncode = 0
            stdout = iter(["step 1\n", "step 2\n"])

            def poll(self):
                return 0

            def wait(self, timeout=None):
                return 0

        return FakeProc()

    monkeypatch.setattr("shutil.which", lambda _name: "/usr/local/bin/mflux-generate-flux2")
    monkeypatch.setattr("subprocess.Popen", fake_popen)

    plan = GenerationPlan(
        model="flux2-klein-4b",
        prompt="minimal studio object",
        quantize=4,
        steps=4,
        seed=2099,
        base_width=1280,
        base_height=832,
        raw_output_path=raw,
    )
    run_generation(plan, dry_run=False)
    assert saw_existing_before_run == [False]
    assert raw.read_bytes() == b"fresh"
