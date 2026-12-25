"""CLI entrypoint for macwalls."""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

from macwalls import __version__
from macwalls.depth_mask import DEFAULT_MYNOTCH_DEPTH_DIR, DepthMaskError, extract_depth_mask
from macwalls.dynamic_heic import create_dynamic_heic
from macwalls.generator import GenerationError, GenerationPlan, run_generation
from macwalls.hardware import DISPLAY_PROFILES, QUALITY_PROFILES, select_hardware_profile
from macwalls.motion import MOTION_PRESETS, MotionWallpaperError, render_motion_wallpaper
from macwalls.presets import (
    PALETTE_MODIFIERS,
    PresetError,
    compose_negative_prompt,
    compose_prompt,
    get_preset,
    list_presets,
)
from macwalls.upscaler import (
    COLOR_GRADES,
    DISPLAY_P3_ICC_PATH,
    UpscaleError,
    choose_upscaler,
    upscale_and_fit,
)
from macwalls.wallpaper import WallpaperApplyError, set_macos_wallpaper

DEFAULT_OUTPUT_DIR = Path.home() / "Pictures" / "MacWalls"


def _cmd_doctor(args: argparse.Namespace) -> int:
    profile = select_hardware_profile(display=args.display, quality=args.quality)
    tools = {
        "mflux-generate": shutil.which("mflux-generate"),
        "mflux-generate-z-image-turbo": shutil.which("mflux-generate-z-image-turbo"),
        "mflux-upscale-seedvr2": shutil.which("mflux-upscale-seedvr2"),
        "realesrgan-ncnn-vulkan": shutil.which("realesrgan-ncnn-vulkan"),
        "wallpapper": shutil.which("wallpapper"),
        "osascript": shutil.which("osascript"),
    }

    if args.json:
        payload = {
            "version": __version__,
            "memory_gb": profile.memory_gb,
            "tier": profile.tier,
            "apple_silicon": profile.is_apple_silicon,
            "target_width": profile.target_width,
            "target_height": profile.target_height,
            "base_width": profile.base_width,
            "base_height": profile.base_height,
            "model": profile.model,
            "quantize": profile.quantize,
            "steps": profile.steps,
            "display_p3": DISPLAY_P3_ICC_PATH.is_file(),
            "tools": {name: bool(path) for name, path in tools.items()},
        }
        print(json.dumps(payload, indent=2))
        return 0

    print(f"macwalls {__version__} — Apple Silicon Wallpaper Doctor")
    print(f"  Memory:          {profile.memory_gb} GiB (tier: {profile.tier})")
    print(f"  Apple Silicon:   {'yes' if profile.is_apple_silicon else 'no'}")
    print(f"  Target display:  {profile.target_width}x{profile.target_height}")
    print(
        f"  Base gen size:   {profile.base_width}x{profile.base_height} "
        f"(model={profile.model}, quantize={profile.quantize}-bit, steps={profile.steps})"
    )
    print(f"  Display P3 ICC:  {'found' if DISPLAY_P3_ICC_PATH.is_file() else 'not found'}")
    print("\nTools:")
    for name, path in tools.items():
        status = path if path else "missing"
        print(f"  {name:<24} {status}")

    if not tools["mflux-generate"]:
        print("\nInstall local MLX generator:\n  uv tool install --upgrade mflux")
    if not tools["wallpapper"]:
        print(
            "\nOptional (for Light/Dark dynamic .heic):\n"
            "  brew tap mczachurski/wallpapper && brew install wallpapper"
        )
    return 0


def _cmd_presets(args: argparse.Namespace) -> int:
    presets_dir = Path(args.presets_dir) if args.presets_dir else None
    presets = list_presets(presets_dir)
    if not presets:
        if args.json:
            print("[]")
            return 0
        print("No presets found.")
        return 1

    if args.json:
        payload = [
            {
                "slug": p.slug,
                "name": p.name,
                "author": p.author,
                "category": p.category,
                "aspect": p.aspect,
                "menu_bar_safe": p.menu_bar_safe,
                "recommended_seed": p.recommended_seed,
                "variants": list(p.variants.keys()),
            }
            for p in presets
        ]
        print(json.dumps(payload, indent=2))
        return 0

    print(f"Available futuristic Mac presets ({len(presets)}):")
    for preset in presets:
        variants = "/".join(preset.variants.keys())
        print(f"  - {preset.slug:<22} [{preset.category}] ({variants}) — {preset.name}")
    return 0


def _build_plan(
    args: argparse.Namespace,
    variant: str,
    raw_output: Path,
    presets_dir: Path | None,
    seed_override: int | None = None,
) -> tuple[GenerationPlan, bool, object]:
    profile = select_hardware_profile(
        display=args.display,
        model_override=args.model,
        quantize_override=args.quantize,
        steps_override=args.steps,
        quality=args.quality,
    )

    if args.preset:
        preset = get_preset(args.preset, presets_dir=presets_dir)
        prompt = compose_prompt(
            preset,
            variant=variant,
            extra_prompt=args.prompt,
            palette=args.palette,
        )
        negative_prompt = compose_negative_prompt(preset, extra_negative=args.negative_prompt)
        seed = seed_override if seed_override is not None else (
            args.seed if args.seed is not None else preset.recommended_seed
        )
        menu_bar_safe = preset.menu_bar_safe and not args.no_menu_bar_safe
    else:
        if not args.prompt:
            raise PresetError("Provide either --preset or --prompt")
        prompt = args.prompt.strip()
        if args.palette != "auto" and args.palette in PALETTE_MODIFIERS and PALETTE_MODIFIERS[args.palette][1]:
            prompt = f"{prompt}, {PALETTE_MODIFIERS[args.palette][1]}"
        negative_prompt = compose_negative_prompt(None, extra_negative=args.negative_prompt)
        seed = seed_override if seed_override is not None else (args.seed if args.seed is not None else 42)
        menu_bar_safe = not args.no_menu_bar_safe

    stepwise_dir = Path(args.stepwise_dir) if getattr(args, "stepwise_dir", None) else None
    plan = GenerationPlan(
        model=profile.model,
        prompt=prompt,
        quantize=profile.quantize,
        steps=profile.steps,
        seed=seed,
        base_width=profile.base_width,
        base_height=profile.base_height,
        raw_output_path=raw_output,
        negative_prompt=negative_prompt,
        guidance=args.guidance,
        low_ram=profile.low_ram,
        stepwise_dir=stepwise_dir,
    )
    return plan, menu_bar_safe, profile


def _cmd_generate(args: argparse.Namespace) -> int:
    presets_dir = Path(args.presets_dir) if args.presets_dir else None
    output_dir = Path(args.output_dir)
    slug = args.preset or "custom"
    batch_count = max(1, min(6, args.batch))
    primary_final = Path(args.output) if args.output else output_dir / f"{slug}-{args.variant}.png"

    try:
        base_plan, menu_bar_safe, profile = _build_plan(
            args, args.variant, output_dir / f"{slug}-{args.variant}.raw.png", presets_dir
        )
        upscaler = choose_upscaler(args.upscaler, profile.preferred_upscaler)
    except (PresetError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr, flush=True)
        return 1

    if args.dry_run:
        cmd = run_generation(base_plan, dry_run=True)
        print("Dry-run plan:")
        print(f"  Hardware tier: {profile.tier} ({profile.memory_gb} GiB, quality={profile.quality})")
        print(f"  Target Retina: {profile.target_width}x{profile.target_height}")
        print(f"  Upscaler:      {upscaler} (grade={args.grade}, menu_bar_safe={menu_bar_safe})")
        print(f"  Batch count:   {batch_count}")
        print(f"  Final output:  {primary_final}")
        print("  Command:       " + " ".join(cmd))
        return 0

    generated_outputs: list[Path] = []
    try:
        for index in range(batch_count):
            seed = base_plan.seed + index * 137
            raw_path = output_dir / f"{slug}-{args.variant}.raw.png"
            item_output = (
                primary_final
                if batch_count == 1
                else output_dir / f"{slug}-{args.variant}-seed{seed}.png"
            )
            plan, menu_bar_safe, profile = _build_plan(
                args,
                args.variant,
                raw_path,
                presets_dir,
                seed_override=seed,
            )
            if batch_count > 1:
                print(f"[macwalls:stage] batch index={index + 1} total={batch_count} seed={seed}", flush=True)
            print(
                f"[macwalls:stage] generate model={profile.model} steps={profile.steps} "
                f"size={profile.base_width}x{profile.base_height} seed={seed}",
                flush=True,
            )
            run_generation(plan, dry_run=False)
            print(
                f"[macwalls:stage] upscale backend={upscaler} "
                f"target={profile.target_width}x{profile.target_height} grade={args.grade}",
                flush=True,
            )
            upscale_and_fit(
                input_path=raw_path,
                output_path=item_output,
                target_width=profile.target_width,
                target_height=profile.target_height,
                upscaler=upscaler,
                menu_bar_safe=menu_bar_safe,
                apply_display_p3=not args.no_p3,
                grade=args.grade,
                variant=args.variant,
            )
            generated_outputs.append(item_output)
            print(f"[macwalls:stage] preview output={item_output}", flush=True)
            print(f"Generated Retina wallpaper: {item_output}", flush=True)

        if batch_count > 1 and generated_outputs:
            shutil.copy2(generated_outputs[-1], primary_final)

        final_path = primary_final
        if args.depth_mask:
            print("[macwalls:stage] depth-mask", flush=True)
            sync_dir = DEFAULT_MYNOTCH_DEPTH_DIR if args.sync_mynotch else None
            mask_res = extract_depth_mask(final_path, sync_mynotch_dir=sync_dir)
            print(
                f"Generated Depth Clock mask ({mask_res.backend}, "
                f"coverage={mask_res.foreground_coverage:.1%}): {mask_res.mask_path}",
                flush=True,
            )
            if mask_res.synced_dir:
                print(f"Synced depth pair to MyNotch Stage Mode: {mask_res.synced_dir}", flush=True)
        if args.apply:
            print("[macwalls:stage] apply", flush=True)
            set_macos_wallpaper(final_path)
            print("Applied wallpaper to all macOS desktops.", flush=True)
        print(f"[macwalls:stage] done output={final_path}", flush=True)
    except (PresetError, ValueError, GenerationError, UpscaleError, WallpaperApplyError, DepthMaskError) as exc:
        print(f"Error: {exc}", file=sys.stderr, flush=True)
        return 1

    return 0


def _cmd_dynamic(args: argparse.Namespace) -> int:
    presets_dir = Path(args.presets_dir) if args.presets_dir else None
    output_dir = Path(args.output_dir)
    slug = args.preset or "custom"
    dark_final = output_dir / f"{slug}-dark.png"
    light_final = output_dir / f"{slug}-light.png"
    heic_path = Path(args.output) if args.output else output_dir / f"{slug}-dynamic.heic"

    for variant, final_path in (("light", light_final), ("dark", dark_final)):
        raw_path = output_dir / f"{slug}-{variant}.raw.png"
        try:
            plan, menu_bar_safe, profile = _build_plan(args, variant, raw_path, presets_dir)
            upscaler = choose_upscaler(args.upscaler, profile.preferred_upscaler)
            if not args.dry_run:
                print(
                    f"[macwalls:stage] generate variant={variant} model={profile.model} steps={profile.steps}",
                    flush=True,
                )
            cmd = run_generation(plan, dry_run=args.dry_run)
        except (PresetError, ValueError, GenerationError) as exc:
            print(f"Error: {exc}", file=sys.stderr, flush=True)
            return 1

        if args.dry_run:
            print(f"[{variant}] " + " ".join(cmd))
        else:
            print(f"[macwalls:stage] upscale variant={variant} backend={upscaler}", flush=True)
            upscale_and_fit(
                input_path=raw_path,
                output_path=final_path,
                target_width=profile.target_width,
                target_height=profile.target_height,
                upscaler=upscaler,
                menu_bar_safe=menu_bar_safe,
                apply_display_p3=not args.no_p3,
                grade=args.grade,
                variant=variant,
            )

    if not args.dry_run:
        print("[macwalls:stage] package-heic", flush=True)
    result = create_dynamic_heic(
        dark_image=dark_final,
        light_image=light_final,
        output_heic=heic_path,
        dry_run=args.dry_run,
    )
    print(result.message, flush=True)
    if result.built and args.depth_mask:
        print("[macwalls:stage] depth-mask", flush=True)
        sync_dir = DEFAULT_MYNOTCH_DEPTH_DIR if args.sync_mynotch else None
        mask_res = extract_depth_mask(dark_final, sync_mynotch_dir=sync_dir)
        print(f"Generated Depth Clock mask ({mask_res.backend}): {mask_res.mask_path}", flush=True)
    if result.built and args.apply:
        print("[macwalls:stage] apply", flush=True)
        set_macos_wallpaper(result.output_heic)
        print("Applied dynamic .heic wallpaper to all macOS desktops.", flush=True)
    if not args.dry_run:
        print(f"[macwalls:stage] done output={result.output_heic}", flush=True)
    return 0


def _cmd_depth_mask(args: argparse.Namespace) -> int:
    source = Path(args.image)
    out = Path(args.output) if args.output else None
    sync_dir = DEFAULT_MYNOTCH_DEPTH_DIR if args.sync_mynotch else None
    try:
        res = extract_depth_mask(
            source,
            output_path=out,
            backend=args.backend,
            sync_mynotch_dir=sync_dir,
        )
    except (DepthMaskError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    print(
        f"Depth mask saved: {res.mask_path} "
        f"(backend={res.backend}, coverage={res.foreground_coverage:.1%})"
    )
    if res.synced_dir:
        print(f"Synced to MyNotch Stage Mode: {res.synced_dir}")
    return 0


def _cmd_motion(args: argparse.Namespace) -> int:
    source = Path(args.image)
    out = Path(args.output) if args.output else None
    sync_dir = DEFAULT_MYNOTCH_DEPTH_DIR if args.sync_mynotch else None
    try:
        cmd, out_path, synced = render_motion_wallpaper(
            image_path=source,
            output_mp4=out,
            preset=args.preset,
            duration_seconds=args.duration,
            fps=args.fps,
            dry_run=args.dry_run,
            sync_mynotch_dir=sync_dir,
        )
    except (MotionWallpaperError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    if args.dry_run:
        print("Dry-run motion command: " + " ".join(cmd))
        print(f"Planned MP4: {out_path}")
        return 0

    print(f"Motion wallpaper saved: {out_path}")
    if synced:
        print(f"Synced to MyNotch Stage / Lock Desk: {synced}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser."""
    parser = argparse.ArgumentParser(
        prog="macwalls",
        description="Local Apple Silicon futuristic wallpaper generator & Retina upscaler for macOS",
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    sub = parser.add_subparsers(dest="command", required=True)

    doc = sub.add_parser("doctor", help="Inspect Mac hardware, Retina resolution, and local tools")
    doc.add_argument("--display", default="auto", help=f"auto, WxH, or {', '.join(DISPLAY_PROFILES)}")
    doc.add_argument("--quality", default="auto", choices=QUALITY_PROFILES, help="Speed vs studio quality")
    doc.add_argument("--json", action="store_true", help="Emit hardware diagnostics as JSON")
    doc.set_defaults(func=_cmd_doctor)

    pre = sub.add_parser("presets", help="List available futuristic Mac prompt presets")
    pre.add_argument("--presets-dir", default=None, help="Optional custom presets directory")
    pre.add_argument("--json", action="store_true", help="Emit presets list as JSON")
    pre.set_defaults(func=_cmd_presets)

    for cmd_name, cmd_help, fn in (
        ("generate", "Generate and upscale a single Mac Retina wallpaper", _cmd_generate),
        ("dynamic", "Generate Light + Dark pair and package a macOS .heic wallpaper", _cmd_dynamic),
    ):
        p = sub.add_parser(cmd_name, help=cmd_help)
        p.add_argument("--preset", default="futuristic-titanium", help="Preset slug (see `macwalls presets`)")
        p.add_argument("--presets-dir", default=None, help="Optional custom presets directory")
        p.add_argument("--prompt", default=None, help="Custom prompt or modifier appended to preset")
        if cmd_name == "generate":
            p.add_argument("--variant", default="dark", help="Preset variant (e.g. dark, light)")
        p.add_argument(
            "--palette",
            default="auto",
            choices=tuple(PALETTE_MODIFIERS.keys()),
            help="Curated Apple-style color & light palette modifier",
        )
        p.add_argument("--negative-prompt", default=None, help="Extra negative guidance terms")
        p.add_argument("--display", default="auto", help=f"auto, WxH, or {', '.join(DISPLAY_PROFILES)}")
        p.add_argument("--quality", default="auto", choices=QUALITY_PROFILES, help="auto/studio (8 steps) or fast (4 steps)")
        p.add_argument("--model", default=None, help="Override mflux model (e.g. z-image-turbo, flux2-klein-9b, schnell)")
        p.add_argument("--quantize", type=int, choices=(4, 8), default=None, help="Override bit quantization")
        p.add_argument("--steps", type=int, default=None, help="Override inference steps")
        p.add_argument("--guidance", type=float, default=None, help="Override classifier-free guidance scale")
        p.add_argument("--seed", type=int, default=None, help="Random seed for reproducibility")
        if cmd_name == "generate":
            p.add_argument("--batch", type=int, default=1, help="Generate N varied compositions sequentially (1..6)")
        p.add_argument(
            "--grade",
            default="vivid",
            choices=COLOR_GRADES,
            help="Post-process studio color grading (vivid, natural, raw)",
        )
        p.add_argument(
            "--upscaler",
            default="auto",
            choices=("auto", "pillow", "seedvr2", "realesrgan"),
            help="Upscaling backend",
        )
        p.add_argument("--output-dir", default=str(DEFAULT_OUTPUT_DIR), help="Directory for outputs")
        p.add_argument("--output", default=None, help="Explicit output file path")
        p.add_argument("--no-menu-bar-safe", action="store_true", help="Disable subtle top menu-bar vignette")
        p.add_argument("--no-p3", action="store_true", help="Skip Display P3 ICC profile embedding")
        p.add_argument("--stepwise-dir", default=None, help="Optional directory for stepwise intermediate PNG previews")
        p.add_argument("--depth-mask", action="store_true", help="Extract foreground cutout PNG for Depth Clocks")
        p.add_argument("--sync-mynotch", action="store_true", help="Copy depth wallpaper + mask into ~/.mynotch/stage-depth")
        p.add_argument("--apply", action="store_true", help="Immediately apply as macOS desktop wallpaper")
        p.add_argument("--dry-run", action="store_true", help="Print generation plan without executing")
        p.set_defaults(func=fn)

    dm = sub.add_parser("depth-mask", help="Extract an RGBA foreground cutout mask for Depth Clocks")
    dm.add_argument("image", help="Path to source wallpaper image")
    dm.add_argument("--output", default=None, help="Explicit mask output path (.depth-mask.png)")
    dm.add_argument("--backend", default="auto", choices=("auto", "vision", "saliency"), help="Mask extraction backend")
    dm.add_argument("--sync-mynotch", action="store_true", help="Copy pair into ~/.mynotch/stage-depth for MyNotch Stage Mode")
    dm.set_defaults(func=_cmd_depth_mask)

    mo = sub.add_parser("motion", help="Render a seamless looping MP4 motion wallpaper for Stage Mode & Lock Desk")
    mo.add_argument("image", help="Path to source wallpaper image")
    mo.add_argument("--output", default=None, help="Explicit output .mp4 path")
    mo.add_argument("--preset", default="drift", choices=MOTION_PRESETS, help="Loop camera animation preset")
    mo.add_argument("--duration", type=float, default=6.0, help="Loop duration in seconds (2..30)")
    mo.add_argument("--fps", type=int, default=30, help="Frames per second (15..60)")
    mo.add_argument("--sync-mynotch", action="store_true", help="Copy MP4 into ~/.mynotch/stage-depth/current-motion.mp4")
    mo.add_argument("--dry-run", action="store_true", help="Print ffmpeg command without executing")
    mo.set_defaults(func=_cmd_motion)

    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint."""
    parser = build_parser()
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
