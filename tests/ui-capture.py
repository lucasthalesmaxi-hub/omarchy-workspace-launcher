#!/usr/bin/env python3
"""Live popup render check for an active Omarchy session.

Captures the real Workspace Launcher popup in en, pt-BR and es, detects the
card border from pixels and verifies:
  * the popup card width matches the 440px logical width at the monitor scale;
  * the popup height is identical across locales (a wrapped hint or row would
    make one locale taller than the others).

Privacy: screenshots are captured into memory, cropped to the popup card region
and only the cropped PNGs plus summary.json are written to a private (0700)
output directory with 0600 files. By default a new random directory is created
under $XDG_RUNTIME_DIR (or the system temporary directory). `--out` accepts a
new path or an existing directory owned by the current user with mode 0700;
symlinks, files and group/world-accessible directories are rejected.

This script temporarily switches ~/.config/omarchy/language, restores it on
exit, closes the popup afterwards and needs `grim` plus Pillow.
"""

from __future__ import annotations

import argparse
import io
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

try:
    from PIL import Image, ImageChops
except ImportError:  # pragma: no cover - depends on the host
    Image = None
    ImageChops = None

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


def _safe_runtime_root() -> Path:
    candidate = os.environ.get("XDG_RUNTIME_DIR")
    if candidate:
        path = Path(candidate)
        try:
            info = os.lstat(path)
        except OSError:
            pass
        else:
            if (
                stat.S_ISDIR(info.st_mode)
                and info.st_uid == os.geteuid()
                and stat.S_IMODE(info.st_mode) & 0o077 == 0
            ):
                return path
    return Path(tempfile.gettempdir())


def validate_private_dir(path: Path) -> None:
    try:
        info = os.lstat(path)
    except OSError as exc:
        raise AssertionError(f"cannot inspect output directory {path}: {exc}") from exc
    if stat.S_ISLNK(info.st_mode):
        raise AssertionError(f"refusing output directory {path}: symlink")
    if not stat.S_ISDIR(info.st_mode):
        raise AssertionError(f"refusing output directory {path}: not a directory")
    if info.st_uid != os.geteuid():
        raise AssertionError(f"refusing output directory {path}: owned by another user")
    mode = stat.S_IMODE(info.st_mode)
    if mode & 0o077:
        raise AssertionError(
            f"refusing output directory {path}: directory is not private "
            f"(mode {mode:04o}; use a new path or chmod 700)"
        )


def prepare_output_dir(out: str | None) -> Path:
    if out is None:
        base = _safe_runtime_root()
        try:
            return Path(
                tempfile.mkdtemp(prefix="workspace-launcher-ui-capture-", dir=str(base))
            )
        except OSError as exc:
            raise AssertionError(
                f"cannot create private output directory under {base}: {exc}"
            ) from exc

    path = Path(out).expanduser()
    try:
        os.lstat(path)
    except FileNotFoundError:
        parent = path.parent
        if not parent.is_dir():
            raise AssertionError(f"output parent directory does not exist: {parent}") from None
        try:
            os.mkdir(path, 0o700)
        except FileExistsError:
            pass
        except OSError as exc:
            raise AssertionError(f"cannot create output directory {path}: {exc}") from exc
        else:
            os.chmod(path, 0o700)
            return path
    validate_private_dir(path)
    return path


def write_private_bytes(path: Path, data: bytes) -> None:
    """Atomically write `data` with mode 0600, replacing symlinks without following them."""
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_name, 0o600)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def capture_png() -> bytes:
    result = subprocess.run(
        ["grim", "-t", "png", "-"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if result.returncode != 0:
        detail = result.stderr.decode("utf-8", "replace").strip()
        raise AssertionError(f"grim failed: {detail or f'exit {result.returncode}'}")
    if not result.stdout:
        raise AssertionError("grim returned no image data")
    return result.stdout


def screenshot_image(data: bytes):
    if Image is None:
        raise AssertionError("Pillow is not installed (python3-pil)")
    try:
        image = Image.open(io.BytesIO(data))
        image.load()
        return image.convert("RGB")
    except Exception as exc:
        raise AssertionError(f"cannot decode screenshot: {exc}") from exc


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


def _accent_mask(image, accent: tuple[int, int, int], tolerance: int = 40):
    red, green, blue = image.split()

    def table(target: int) -> list[int]:
        return [255 if abs(value - target) <= tolerance else 0 for value in range(256)]

    return ImageChops.darker(
        ImageChops.darker(red.point(table(accent[0])), green.point(table(accent[1]))),
        blue.point(table(accent[2])),
    )


def detect_card(image, accent: tuple[int, int, int]) -> list[tuple[int, int, int, int]]:
    """Return candidate popup card boxes (left, top, right, bottom) from pixels."""
    mask = _accent_mask(image, accent)
    width, _ = image.size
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


def verify_popup_candidate(
    before,
    after,
    box: tuple[int, int, int, int],
    accent: tuple[int, int, int],
    tolerance: int = 40,
) -> bool:
    """Confirm that `box` newly appeared in `after` rather than being an existing window."""
    if before.size != after.size:
        return False
    left, top, right, bottom = box
    crop_box = (left, top, right + 1, bottom + 1)
    before_crop = before.crop(crop_box)
    after_crop = after.crop(crop_box)
    diff = ImageChops.difference(before_crop, after_crop)
    diff_bytes = diff.tobytes()
    total_pixels = (right - left + 1) * (bottom - top + 1)
    if total_pixels <= 0:
        return False
    changed_pixels = sum(
        1
        for i in range(0, len(diff_bytes), 3)
        if max(diff_bytes[i], diff_bytes[i + 1], diff_bytes[i + 2]) > 12
    )
    if (changed_pixels / total_pixels) < 0.50:
        return False

    before_pixels = before_crop.load()
    diff_pixels = diff.load()
    crop_w = right - left + 1
    crop_h = bottom - top + 1
    border_rows = (0, crop_h - 1)
    border_total = crop_w * len(border_rows)
    before_accent = 0
    border_changed = 0
    for y in border_rows:
        for x in range(crop_w):
            r, g, b = before_pixels[x, y]
            if (
                abs(r - accent[0]) <= tolerance
                and abs(g - accent[1]) <= tolerance
                and abs(b - accent[2]) <= tolerance
            ):
                before_accent += 1
            if max(diff_pixels[x, y]) > 12:
                border_changed += 1
    if (before_accent / border_total) >= 0.50:
        return False
    if (border_changed / border_total) < 0.70:
        return False
    return True


def select_popup_card(
    before,
    after,
    accent: tuple[int, int, int],
    expected_widths: list[tuple[float, int]],
) -> tuple[int, int, int, int, float]:
    """Identify the unique newly-opened popup card or fail without writing."""
    candidates = detect_card(after, accent)
    width_matched: list[tuple[int, int, int, int, float]] = []
    for left, top, right, bottom in candidates:
        physical_width = right - left + 1
        for scale, expected in expected_widths:
            if abs(physical_width - expected) <= 2:
                width_matched.append((left, top, right, bottom, scale))
                break
    if not width_matched:
        found = ", ".join(f"{right - left + 1}px" for left, _, right, _ in candidates)
        raise AssertionError(f"detected widths: {found or 'none'}")

    verified = [
        candidate
        for candidate in width_matched
        if verify_popup_candidate(before, after, candidate[:4], accent)
    ]
    if not verified:
        raise AssertionError(
            f"{len(width_matched)} width-matched card(s) failed before/after popup verification"
        )
    if len(verified) > 1:
        raise AssertionError(
            f"ambiguous popup match: {len(verified)} newly-appeared cards matched expected width"
        )
    return verified[0]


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
    if Image is None or ImageChops is None:
        print("SKIP ui-capture: Pillow is not installed (python3-pil)", file=sys.stderr)
        return 2
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        default=None,
        help=(
            "private output directory (default: a new random 0700 directory under "
            "$XDG_RUNTIME_DIR or the system temporary directory); an existing "
            "directory must be owned by you and have mode 0700"
        ),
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

    try:
        out_dir = prepare_output_dir(args.out)
    except AssertionError as exc:
        print(f"ui-capture: {exc}", file=sys.stderr)
        return 2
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
                before_image = screenshot_image(capture_png())
                opened = run(["omarchy-shell", "-q", PLUGIN_ID, "togglePopup"])
                time.sleep(args.open_wait)
                if opened.returncode != 0:
                    hide()
                    unmatched_note = f"togglePopup failed: {opened.stderr.strip()}"
                    time.sleep(0.8)
                    continue
                after_image = screenshot_image(capture_png())
                hide()
                time.sleep(0.2)
                try:
                    matched = select_popup_card(
                        before_image, after_image, accent, expected_widths
                    )
                except AssertionError as exc:
                    unmatched_note = str(exc)
                    time.sleep(0.8)
                    continue
                left, top, right, bottom, scale = matched
                cropped = after_image.crop((left, top, right + 1, bottom + 1))
                buffer = io.BytesIO()
                cropped.save(buffer, format="PNG")
                write_private_bytes(shot, buffer.getvalue())
                break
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
        write_private_bytes(
            out_dir / "summary.json",
            (json.dumps(summary, indent=2) + "\n").encode("utf-8"),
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
