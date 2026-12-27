#!/usr/bin/env python3
"""Privacy and safety checks for tests/ui-capture.py.

The capture helper must render only inside an isolated Quickshell fixture
(never invoking grim or capturing the user's desktop), create private 0700
output directories, reject unsafe existing destinations, write files atomically
with mode 0600 and replace symlinks without following them. These checks run
without a display, quickshell or Pillow.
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

        qml = module.build_fixture_qml(
            widget_url="file:///tmp/BarWidget.qml",
            fixture_config_path="/tmp/fixture.json",
            grab_path="/tmp/grab.png",
            popup_width=440,
            open_wait_ms=800,
        )
        for token in (
            "ShellRoot",
            "FloatingWindow",
            "BorderSurface",
            "workspaceLauncherPopup",
            "frame.grabToImage",
        ):
            if token not in qml:
                raise AssertionError(f"fixture QML is missing {token}")

        if module.parse_fixture_output("DEBUG qml: FIXTURE_SAVED 422 330 422\n") != (422, 330, 422):
            raise AssertionError("failed to parse valid FIXTURE_SAVED line")
        expect_error(
            lambda: module.parse_fixture_output("DEBUG qml: FIXTURE_ERROR width mismatch\n"),
            "width mismatch",
        )
        expect_error(
            lambda: module.parse_fixture_output("no saved marker\n"),
            "did not produce a popup grab",
        )

        module.verify_locale_heights(
            [
                {"locale": "en", "physical": [528, 413]},
                {"locale": "pt-BR", "physical": [528, 413]},
            ]
        )
        expect_error(
            lambda: module.verify_locale_heights(
                [
                    {"locale": "en", "physical": [528, 413]},
                    {"locale": "pt-BR", "physical": [528, 430]},
                ]
            ),
            "popup height differs across locales",
        )

    source = (ROOT / "tests" / "ui-capture.py").read_text(encoding="utf-8")
    if "grim" in source.replace("no `grim`", ""):
        raise AssertionError("ui-capture.py must not invoke grim or capture the desktop")
    for needle in (
        "prepare_output_dir(args.out)",
        "write_private_bytes(shot",
        'out_dir / "summary.json"',
        "frame.grabToImage",
    ):
        if needle not in source:
            raise AssertionError(f"ui-capture.py is missing isolated capture guard: {needle}")
    if "Path(args.out)" in source:
        raise AssertionError("ui-capture.py must validate --out through prepare_output_dir")

    print("UI capture privacy checks OK: isolated Quickshell fixture, private 0700 output, 0600 atomic writes")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AssertionError as exc:
        print(f"UI capture privacy check failed: {exc}", file=sys.stderr)
        sys.exit(1)
