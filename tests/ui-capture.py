#!/usr/bin/env python3
"""Live popup render check for an active Omarchy session.

Captures the real Workspace Launcher popup in en, pt-BR and es, detects the
card border from pixels and verifies:
  * the popup card width matches the 440px logical width at the monitor scale;
  * the popup height is identical across locales (a wrapped hint or row would
    make one locale taller than the others).

This script temporarily switches ~/.config/omarchy/language, restores it on
exit, closes the popup afterwards and needs `grim` plus Pillow. Use `--out` to
keep the full-screen captures and `summary.json` for visual inspection.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

try:
    from PIL import Image, ImageChops
except ImportError:  # pragma: no cover - depends on the host
    print("SKIP ui-capture: Pillow is not installed (python3-pil)", file=sys.stderr)
    raise SystemExit(2)

ROOT = Path(__file__).resolve().parent.parent
LOCALES = ("en", "pt-BR", "es")
PLUGIN_ID = "ltm.workspace-launcher"

QML = (ROOT / "BarWidget.qml").read_text(encoding="utf-8")
WIDTH_MATCH = re.search(
    r"root\.wizardOpen \? Style\.space\(\d+\) : Style\.space\((\d+)\)", QML
)
if not WIDTH_MATCH:
    print("ui-capture: cannot read popup width from BarWidget.qml", file=sys.stderr)
    raise SystemExit(2)
POPUP_WIDTH = int(WIDTH_MATCH.group(1))


def run(command: list[str], *, check: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        command,
        check=check,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def accent_rgb() -> tuple[int, int, int]:
    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    colors = config_home / "omarchy" / "current" / "theme" / "colors.toml"
    try:
        text = colors.read_text(encoding="utf-8")
        match = re.search(r'^\s*accent\s*=\s*"#([0-9a-fA-F]{6})"', text, re.MULTILINE)
        if match:
            value = match.group(1)
            return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16))
    except OSError:
        pass
    return (69, 125, 243)


def detect_card(shot: Path, accent: tuple[int, int, int]) -> list[tuple[int, int, int, int]]:
    """Return candidate popup card boxes (left, top, right, bottom) from pixels."""
    image = Image.open(shot).convert("RGB")
    red, green, blue = image.split()
    tolerance = 40

    def table(target: int) -> list[int]:
        return [255 if abs(value - target) <= tolerance else 0 for value in range(256)]

    mask = ImageChops.darker(
        ImageChops.darker(red.point(table(accent[0])), green.point(table(accent[1]))),
        blue.point(table(accent[2])),
    )
    width, height = image.size
    data = mask.tobytes()
    runs: list[tuple[int, int, int]] = []
    # The popup border is a long horizontal accent run at the top and bottom.
    for match in re.finditer(rb"\xff{60,}", data):
        start, end = match.start(), match.end()
        row, x1 = divmod(start, width)
        if x1 + (end - start) <= width:
            runs.append((row, x1, x1 + end - start - 1))
    # Other accented surfaces can produce long runs too (focused window
    # borders, bars). Group runs that share the same left/right extent; the
    # popup border is the group whose top and bottom lines enclose a card.
    groups: dict[tuple[int, int], list[int]] = {}
    for row, x1, x2 in runs:
        groups.setdefault((x1, x2), []).append(row)
    cards = []
    for (x1, x2), rows in groups.items():
        top, bottom = min(rows), max(rows)
        if bottom - top >= 80 and x2 - x1 >= 80:
            cards.append((x1, top, x2, bottom))
    if not cards:
        raise AssertionError("popup border not found in screenshot")
    return cards


def monitor_scales() -> list[float]:
    try:
        result = run(["hyprctl", "monitors", "-j"], check=True)
        monitors = json.loads(result.stdout)
    except (OSError, subprocess.CalledProcessError, json.JSONDecodeError):
        return [1.0]
    scales = []
    for monitor in monitors:
        try:
            scale = float(monitor.get("scale", 1.0))
        except (TypeError, ValueError):
            scale = 1.0
        if scale > 0 and scale not in scales:
            scales.append(scale)
    return scales or [1.0]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        default=str(Path(os.environ.get("TMPDIR", "/tmp")) / "workspace-launcher-ui-capture"),
        help="directory for screenshots and summary.json",
    )
    parser.add_argument(
        "--locales",
        default=",".join(LOCALES),
        help="comma-separated locales to capture (default: en,pt-BR,es)",
    )
    parser.add_argument("--settle", type=float, default=1.6, help="seconds to wait after language change")
    parser.add_argument("--open-wait", type=float, default=0.9, help="seconds to wait after opening popup")
    args = parser.parse_args()

    locales = [item.strip() for item in args.locales.split(",") if item.strip()]
    if not locales:
        print("ui-capture: no locales selected", file=sys.stderr)
        return 2
    unknown = [item for item in locales if item not in LOCALES]
    if unknown:
        print(f"ui-capture: unsupported locales: {unknown}", file=sys.stderr)
        return 2

    for binary in ("omarchy-shell", "grim", "hyprctl"):
        if not shutil.which(binary):
            print(f"ui-capture: {binary} not found in PATH", file=sys.stderr)
            print("ui-capture: run this inside an active Omarchy session", file=sys.stderr)
            return 2
    shell_ready = False
    for _ in range(20):
        if run(["omarchy-shell", "shell", "ping"]).returncode == 0:
            shell_ready = True
            break
        time.sleep(0.5)
    if not shell_ready:
        print("ui-capture: Omarchy shell is not responding; run inside the session", file=sys.stderr)
        return 2

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    language_file = config_home / "omarchy" / "language"
    original_language = language_file.read_bytes() if language_file.exists() else None
    accent = accent_rgb()
    scales = monitor_scales()

    def hide() -> None:
        run(["omarchy-shell", "-q", PLUGIN_ID, "hide"])

    def restore() -> None:
        hide()
        if original_language is None:
            try:
                language_file.unlink()
            except FileNotFoundError:
                pass
        else:
            language_file.parent.mkdir(parents=True, exist_ok=True)
            language_file.write_bytes(original_language)

    def on_signal(_signum, _frame) -> None:
        raise KeyboardInterrupt

    previous_handlers = {
        sig: signal.signal(sig, on_signal) for sig in (signal.SIGINT, signal.SIGTERM)
    }

    captures = []
    try:
        hide()
        language_file.parent.mkdir(parents=True, exist_ok=True)
        for locale in locales:
            language_file.write_text(locale + "\n", encoding="utf-8")
            time.sleep(args.settle)
            expected_widths = [
                (scale, round(POPUP_WIDTH * scale)) for scale in scales
            ]
            shot = out_dir / f"{locale}.png"
            matched = None
            unmatched_note = ""
            for _attempt in range(3):
                hide()
                time.sleep(0.3)
                opened = run(["omarchy-shell", "-q", PLUGIN_ID, "togglePopup"])
                time.sleep(args.open_wait)
                run(["grim", str(shot)], check=True)
                hide()
                time.sleep(0.2)
                if opened.returncode != 0:
                    unmatched_note = f"togglePopup failed: {opened.stderr.strip()}"
                    time.sleep(0.8)
                    continue
                candidates = detect_card(shot, accent)
                for left, top, right, bottom in candidates:
                    physical_width = right - left + 1
                    for scale, expected in expected_widths:
                        if abs(physical_width - expected) <= 2:
                            matched = (left, top, right, bottom, scale)
                            break
                    if matched:
                        break
                if matched:
                    break
                found = ", ".join(
                    f"{right - left + 1}px" for left, _, right, _ in candidates
                )
                unmatched_note = f"detected widths: {found or 'none'}"
                time.sleep(0.8)
            if not matched:
                expected = ", ".join(
                    f"{width}px @ scale {scale:g}" for scale, width in expected_widths
                )
                raise AssertionError(
                    f"{locale}: popup width not found ({unmatched_note}; expected: {expected})"
                )
            left, top, right, bottom, scale = matched
            physical_width = right - left + 1
            physical_height = bottom - top + 1
            captures.append(
                {
                    "locale": locale,
                    "screenshot": str(shot),
                    "bbox": [left, top, right, bottom],
                    "physical": [physical_width, physical_height],
                    "logical": [round(physical_width / scale, 1), round(physical_height / scale, 1)],
                    "scale": scale,
                }
            )
            print(
                f"{locale}: card {physical_width}x{physical_height}px "
                f"({captures[-1]['logical'][0]:g}x{captures[-1]['logical'][1]:g} logical @ {scale:g})"
            )

        if len(captures) > 1:
            heights = [item["physical"][1] for item in captures]
            if max(heights) - min(heights) > 2:
                details = ", ".join(
                    f"{item['locale']}={item['physical'][1]}px" for item in captures
                )
                raise AssertionError(
                    f"popup height differs across locales (wrapped text?): {details}"
                )

        summary = {
            "popupWidth": POPUP_WIDTH,
            "accent": list(accent),
            "captures": captures,
        }
        (out_dir / "summary.json").write_text(
            json.dumps(summary, indent=2) + "\n", encoding="utf-8"
        )
        print(f"UI capture OK: {len(captures)} locale(s), screenshots in {out_dir}")
        return 0
    except KeyboardInterrupt:
        print("ui-capture: interrupted", file=sys.stderr)
        return 130
    except AssertionError as exc:
        print(f"UI capture failed: {exc}", file=sys.stderr)
        return 1
    finally:
        restore()
        for sig, handler in previous_handlers.items():
            signal.signal(sig, handler)


if __name__ == "__main__":
    sys.exit(main())
