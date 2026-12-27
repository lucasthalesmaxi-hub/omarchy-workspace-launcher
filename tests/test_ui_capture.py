#!/usr/bin/env python3
"""Privacy and safety checks for tests/ui-capture.py.

The live capture helper must create private output directories, reject unsafe
existing destinations, never persist full-screen screenshots, write files
atomically with mode 0600 and replace symlinks without following them. These
checks run without a display, grim or Pillow.
"""

from __future__ import annotations

import importlib.util
import os
import stat
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_capture_module():
    path = ROOT / "tests" / "ui-capture.py"
    spec = importlib.util.spec_from_file_location("ui_capture", path)
    if spec is None or spec.loader is None:
        raise AssertionError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def expect_error(action, needle: str) -> None:
    try:
        action()
    except AssertionError as exc:
        if needle not in str(exc):
            raise AssertionError(f"expected error containing {needle!r}, got {exc!r}") from exc
        return
    raise AssertionError(f"expected AssertionError containing {needle!r}")


def main() -> int:
    module = load_capture_module()
    with tempfile.TemporaryDirectory(prefix="ui-capture-test-") as tmp:
        base = Path(tmp)

        previous_runtime = os.environ.get("XDG_RUNTIME_DIR")
        os.environ["XDG_RUNTIME_DIR"] = str(base)
        try:
            default_dir = module.prepare_output_dir(None)
        finally:
            if previous_runtime is None:
                os.environ.pop("XDG_RUNTIME_DIR", None)
            else:
                os.environ["XDG_RUNTIME_DIR"] = previous_runtime
        if default_dir.parent != base:
            raise AssertionError(f"default directory {default_dir} is not under {base}")
        if not default_dir.name.startswith("workspace-launcher-ui-capture-"):
            raise AssertionError(f"unexpected default directory name: {default_dir.name}")
        if stat.S_IMODE(os.lstat(default_dir).st_mode) != 0o700:
            raise AssertionError("default output directory is not mode 0700")
        if default_dir.is_symlink():
            raise AssertionError("default output directory must not be a symlink")

        runtime_link = base / "runtime-link"
        os.symlink(base, runtime_link)
        previous_runtime = os.environ.get("XDG_RUNTIME_DIR")
        os.environ["XDG_RUNTIME_DIR"] = str(runtime_link)
        try:
            if module._safe_runtime_root() == runtime_link:
                raise AssertionError("symlinked XDG_RUNTIME_DIR must not be trusted")
        finally:
            if previous_runtime is None:
                os.environ.pop("XDG_RUNTIME_DIR", None)
            else:
                os.environ["XDG_RUNTIME_DIR"] = previous_runtime

        new_dir = base / "explicit"
        created = module.prepare_output_dir(str(new_dir))
        if created != new_dir or stat.S_IMODE(os.lstat(new_dir).st_mode) != 0o700:
            raise AssertionError("explicit new output directory is not private 0700")
        if module.prepare_output_dir(str(new_dir)) != new_dir:
            raise AssertionError("existing private output directory should be reusable")

        unsafe_mode_dir = base / "unsafe-mode"
        os.mkdir(unsafe_mode_dir, 0o700)
        os.chmod(unsafe_mode_dir, 0o755)
        expect_error(lambda: module.prepare_output_dir(str(unsafe_mode_dir)), "not private")

        linked_dir = base / "linked-dir"
        os.symlink(new_dir, linked_dir)
        expect_error(lambda: module.prepare_output_dir(str(linked_dir)), "symlink")

        regular_file = base / "not-a-dir"
        regular_file.write_text("x", encoding="utf-8")
        expect_error(lambda: module.prepare_output_dir(str(regular_file)), "not a directory")

        expect_error(
            lambda: module.prepare_output_dir(str(base / "missing-parent" / "capture")),
            "parent directory does not exist",
        )

        original_geteuid = os.geteuid
        module.os.geteuid = lambda: original_geteuid() + 1
        try:
            expect_error(lambda: module.prepare_output_dir(str(new_dir)), "owned by another user")
        finally:
            module.os.geteuid = original_geteuid

        victim = base / "victim.txt"
        victim.write_text("keep", encoding="utf-8")
        os.chmod(victim, 0o644)
        private = base / "private"
        os.mkdir(private, 0o700)
        target = private / "locale.png"
        os.symlink(victim, target)
        module.write_private_bytes(target, b"cropped")
        if target.is_symlink() or target.read_bytes() != b"cropped":
            raise AssertionError("write_private_bytes must replace the symlink itself")
        if victim.read_text(encoding="utf-8") != "keep":
            raise AssertionError("write_private_bytes followed the symlink and changed the victim")
        if stat.S_IMODE(os.lstat(target).st_mode) != 0o600:
            raise AssertionError("written capture file is not mode 0600")
        if sorted(item.name for item in private.iterdir()) != ["locale.png"]:
            raise AssertionError("temporary files were left behind in the output directory")

        if module.Image is not None:
            accent = (69, 125, 243)

            def draw_card(img, left: int, top: int, right: int, bottom: int, fill=(24, 24, 32)) -> None:
                px = img.load()
                for y in range(top, bottom + 1):
                    for x in range(left, right + 1):
                        px[x, y] = fill
                for x in range(left, right + 1):
                    px[x, top] = accent
                    px[x, bottom] = accent
                for y in range(top, bottom + 1):
                    px[left, y] = accent
                    px[right, y] = accent

            # A pre-existing window with matching width/accent in `before` must be ignored,
            # while the newly-appeared popup in `after` is selected.
            before = module.Image.new("RGB", (300, 140), (0, 0, 0))
            draw_card(before, 10, 10, 90, 90, fill=(40, 40, 40))

            after = before.copy()
            draw_card(after, 150, 15, 230, 105, fill=(28, 30, 38))

            cards = module.detect_card(after, accent)
            if cards != [(10, 10, 90, 90), (150, 15, 230, 105)]:
                raise AssertionError(f"unexpected detected card boxes: {cards}")

            selected = module.select_popup_card(before, after, accent, [(1.0, 81)])
            if selected != (150, 15, 230, 105, 1.0):
                raise AssertionError(f"expected newly-appeared popup, got: {selected}")

            # If only the pre-existing window is present (no popup opened), fail without selecting it.
            expect_error(
                lambda: module.select_popup_card(before, before.copy(), accent, [(1.0, 81)]),
                "failed before/after popup verification",
            )

            # If two newly-appeared cards match, fail as ambiguous instead of guessing the first.
            ambiguous_after = module.Image.new("RGB", (300, 140), (0, 0, 0))
            draw_card(ambiguous_after, 10, 10, 90, 90)
            draw_card(ambiguous_after, 150, 15, 230, 105)
            expect_error(
                lambda: module.select_popup_card(
                    module.Image.new("RGB", (300, 140), (0, 0, 0)),
                    ambiguous_after,
                    accent,
                    [(1.0, 81)],
                ),
                "ambiguous popup match",
            )

            cropped = after.crop((150, 15, 231, 106))
            if cropped.size != (81, 91):
                raise AssertionError(f"unexpected cropped size: {cropped.size}")

    source = (ROOT / "tests" / "ui-capture.py").read_text(encoding="utf-8")
    for needle in (
        '["grim", "-t", "png", "-"]',
        "prepare_output_dir(args.out)",
        "write_private_bytes(shot",
        'out_dir / "summary.json"',
    ):
        if needle not in source:
            raise AssertionError(f"ui-capture.py is missing privacy guard: {needle}")
    if "Path(args.out)" in source:
        raise AssertionError("ui-capture.py must validate --out through prepare_output_dir")

    print("UI capture privacy checks OK: private 0700 output, strict --out validation, 0600 atomic writes")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AssertionError as exc:
        print(f"UI capture privacy check failed: {exc}", file=sys.stderr)
        sys.exit(1)
