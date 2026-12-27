#!/usr/bin/env python3
"""Isolated popup render check for Workspace Launcher.

Renders the real Workspace Launcher popup content inside an isolated Quickshell
FloatingWindow fixture (never capturing the user's desktop or running shell),
grabs the BorderSurface card directly via QML `grabToImage` in en, pt-BR and es,
and verifies:
  * the popup card width matches the logical width from BarWidget.qml;
  * the popup height is identical across locales (a wrapped hint or row would
    make one locale taller than the others).

Privacy: no `grim` or full-screen desktop capture is ever performed. The
fixture uses an isolated temporary config file, writes only the grabbed popup
card PNGs plus summary.json to a private (0700) output directory with 0600
atomic writes, and cleans up its temporary Quickshell work directory on exit.
"""

from __future__ import annotations

import argparse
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
    from PIL import Image
except ImportError:  # pragma: no cover - depends on the host
    Image = None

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


def build_fixture_qml(
    widget_url: str,
    fixture_config_path: str,
    grab_path: str,
    popup_width: int,
    open_wait_ms: int,
) -> str:
    """Return an isolated ShellRoot QML fixture that grabs only the popup BorderSurface."""
    return f"""import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

ShellRoot {{
  id: root
  property var widget
  property var panel
  property var contentNode
  property int step: 0

  QtObject {{
    id: mockBar
    property string position: "top"
    property real barSize: 28
    property color barForeground: Color.foreground
    property var activePopout: null
    property bool isHorizontal: true
    function requestPopout(k) {{ activePopout = k }}
    function releasePopout(k) {{ if (activePopout === k) activePopout = null }}
    function hideTooltip() {{}}
    function run() {{}}
  }}

  FloatingWindow {{
    id: win
    implicitWidth: 640
    implicitHeight: 640
    color: "transparent"

    Item {{ id: host; width: 200; height: 28; visible: false }}

    BorderSurface {{
      id: frame
      anchors.centerIn: parent
      color: Color.popups.background
      borderSpec: Border.localOrSurfaceSpec(
        "popups",
        "border",
        Color.popups.border,
        Color.popups.border,
        Math.max(1, Style.space(2))
      )
      padding: Style.spacing.popupPadding
      radius: Style.cornerRadius
      width: root.panel ? root.panel.contentWidth : Style.space({popup_width})
      height: root.panel ? root.panel.contentHeight : Style.space(200)

      Item {{
        id: slot
        anchors.fill: parent
        anchors.topMargin: frame.contentTopInset
        anchors.rightMargin: frame.contentRightInset
        anchors.bottomMargin: frame.contentBottomInset
        anchors.leftMargin: frame.contentLeftInset
      }}
    }}
  }}

  Timer {{
    id: timer
    interval: {max(150, open_wait_ms // 2)}
    repeat: true
    running: true
    onTriggered: {{
      if (root.step === 0) {{
        var comp = Qt.createComponent({json.dumps(widget_url)})
        if (comp.status !== Component.Ready) {{
          console.log("FIXTURE_ERROR " + comp.errorString())
          Qt.quit()
          return
        }}
        root.widget = comp.createObject(host, {{
          moduleName: "ui-capture-fixture",
          bar: mockBar,
          height: 28,
          settings: {{ configPath: {json.dumps(fixture_config_path)} }}
        }})
        if (!root.widget) {{
          console.log("FIXTURE_ERROR could not instantiate BarWidget.qml")
          Qt.quit()
          return
        }}
        var list = root.widget.data || []
        for (var i = 0; i < list.length; i++) {{
          if (list[i] && list[i].objectName === "workspaceLauncherPopup") {{
            root.panel = list[i]
            break
          }}
        }}
        if (!root.panel) {{
          console.log("FIXTURE_ERROR workspaceLauncherPopup not found")
          Qt.quit()
          return
        }}
        if (!root.panel.contentItem || root.panel.contentItem.length === 0) {{
          console.log("FIXTURE_ERROR workspaceLauncherPopupContent not found")
          Qt.quit()
          return
        }}
        root.contentNode = root.panel.contentItem[0]
        root.contentNode.parent = slot
        root.widget.popupOpen = true
      }} else if (root.step === 2) {{
        timer.running = false
        var expectedW = Math.round(root.panel.fittedContentWidth(Style.space({popup_width})))
        var logicalW = Math.round(frame.width)
        var logicalH = Math.round(frame.height)
        if (Math.abs(logicalW - expectedW) > 2) {{
          console.log("FIXTURE_ERROR width mismatch: got " + logicalW + ", expected " + expectedW)
          Qt.quit()
          return
        }}
        frame.grabToImage(function(res) {{
          if (!res || !res.saveToFile({json.dumps(grab_path)})) {{
            console.log("FIXTURE_ERROR grabToImage failed")
          }} else {{
            console.log("FIXTURE_SAVED " + logicalW + " " + logicalH + " " + expectedW)
          }}
          Qt.quit()
        }})
      }}
      root.step++
    }}
  }}
}}
"""


def parse_fixture_output(log_text: str) -> tuple[int, int, int]:
    """Parse `FIXTURE_SAVED <logical_w> <logical_h> <expected_w>` or raise AssertionError."""
    errors = [
        line.split("FIXTURE_ERROR ", 1)[1].strip()
        for line in log_text.splitlines()
        if "FIXTURE_ERROR " in line
    ]
    if errors:
        raise AssertionError("; ".join(errors))
    match = re.search(r"FIXTURE_SAVED (\d+) (\d+) (\d+)", log_text)
    if not match:
        raise AssertionError("isolated Quickshell fixture did not produce a popup grab")
    return int(match.group(1)), int(match.group(2)), int(match.group(3))


def verify_locale_heights(captures: list[dict[str, object]]) -> None:
    if len(captures) > 1:
        heights = [int(item["physical"][1]) for item in captures]
        if max(heights) - min(heights) > 2:
            details = ", ".join(
                f"{item['locale']}={item['physical'][1]}px" for item in captures
            )
            raise AssertionError(
                f"popup height differs across locales (wrapped text?): {details}"
            )


def png_dimensions(data: bytes) -> tuple[int, int]:
    if Image is None:
        raise AssertionError("Pillow is not installed (python3-pil)")
    import io

    with Image.open(io.BytesIO(data)) as img:
        return img.size


def capture_locale_fixture(
    locale: str,
    omarchy_path: Path,
    out_dir: Path,
    open_wait_ms: int,
) -> dict[str, object]:
    """Render and grab the popup card for `locale` inside an isolated Quickshell fixture."""
    with tempfile.TemporaryDirectory(
        prefix="ws-launcher-fixture-", dir=str(_safe_runtime_root())
    ) as tmp:
        work = Path(tmp)
        os.chmod(work, 0o700)
        config_dir = work / "config"
        config_dir.mkdir(mode=0o700)
        shell_dir = omarchy_path / "shell"
        for item in shell_dir.iterdir():
            if item.name == "shell.qml":
                continue
            (config_dir / item.name).symlink_to(item)

        fixture_cfg = work / "fixture-config.json"
        fixture_cfg.write_text(
            json.dumps(
                {
                    "apps": [
                        {"name": "Browser", "command": ["/bin/true"], "workspace": 1},
                        {"name": "Editor", "command": ["/bin/true"], "workspace": 2},
                    ]
                }
            ),
            encoding="utf-8",
        )
        raw_grab = work / "grab.png"
        shell_qml = build_fixture_qml(
            widget_url=(ROOT / "BarWidget.qml").resolve().as_uri(),
            fixture_config_path=str(fixture_cfg),
            grab_path=str(raw_grab),
            popup_width=POPUP_WIDTH,
            open_wait_ms=open_wait_ms,
        )
        (config_dir / "shell.qml").write_text(shell_qml, encoding="utf-8")

        env = os.environ.copy()
        env["QT_QPA_PLATFORMTHEME"] = ""
        env["QT_STYLE_OVERRIDE"] = ""
        proc = subprocess.run(
            ["quickshell", "-p", str(config_dir), "--no-color"],
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=15,
        )
        logical_w, logical_h, expected_w = parse_fixture_output(proc.stdout)
        if not raw_grab.is_file():
            raise AssertionError(f"{locale}: fixture did not write grab image")
        png_bytes = raw_grab.read_bytes()

    physical_w, physical_h = png_dimensions(png_bytes)
    shot = out_dir / f"{locale}.png"
    write_private_bytes(shot, png_bytes)
    scale = round(physical_w / logical_w, 2) if logical_w else 1.0
    return {
        "locale": locale,
        "screenshot": str(shot),
        "physical": [physical_w, physical_h],
        "logical": [logical_w, logical_h],
        "expectedLogicalWidth": expected_w,
        "scale": scale,
    }


def main() -> int:
    if Image is None:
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
    parser.add_argument(
        "--settle",
        type=float,
        default=0.4,
        help="seconds to wait after language change",
    )
    parser.add_argument(
        "--open-wait",
        type=float,
        default=0.8,
        help="seconds to wait for fixture popup layout before grabbing",
    )
    args = parser.parse_args()

    locales = [item.strip() for item in args.locales.split(",") if item.strip()]
    if not locales:
        print("ui-capture: no locales selected", file=sys.stderr)
        return 2
    unknown = [item for item in locales if item not in LOCALES]
    if unknown:
        print(f"ui-capture: unsupported locales: {unknown}", file=sys.stderr)
        return 2

    if not shutil.which("quickshell"):
        print("ui-capture: quickshell not found in PATH", file=sys.stderr)
        return 2
    omarchy_path = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy"))
    if not (omarchy_path / "shell").is_dir():
        print(f"ui-capture: Omarchy shell directory not found at {omarchy_path / 'shell'}", file=sys.stderr)
        return 2

    try:
        out_dir = prepare_output_dir(args.out)
    except AssertionError as exc:
        print(f"ui-capture: {exc}", file=sys.stderr)
        return 2

    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    language_file = config_home / "omarchy" / "language"
    original_language = language_file.read_bytes() if language_file.exists() else None

    def restore() -> None:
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
        language_file.parent.mkdir(parents=True, exist_ok=True)
        for locale in locales:
            language_file.write_text(locale + "\n", encoding="utf-8")
            time.sleep(args.settle)
            entry = capture_locale_fixture(
                locale=locale,
                omarchy_path=omarchy_path,
                out_dir=out_dir,
                open_wait_ms=max(200, int(args.open_wait * 1000)),
            )
            captures.append(entry)
            print(
                f"{locale}: card {entry['physical'][0]}x{entry['physical'][1]}px "
                f"({entry['logical'][0]}x{entry['logical'][1]} logical @ {entry['scale']:g})"
            )

        verify_locale_heights(captures)

        summary = {
            "mode": "isolated-quickshell-fixture",
            "popupWidth": POPUP_WIDTH,
            "captures": captures,
        }
        write_private_bytes(
            out_dir / "summary.json",
            (json.dumps(summary, indent=2) + "\n").encode("utf-8"),
        )
        print(f"UI capture OK: {len(captures)} locale(s), isolated fixture grabs in {out_dir}")
        return 0
    except KeyboardInterrupt:
        print("ui-capture: interrupted", file=sys.stderr)
        return 130
    except (AssertionError, subprocess.TimeoutExpired) as exc:
        print(f"UI capture failed: {exc}", file=sys.stderr)
        return 1
    finally:
        restore()
        for sig, handler in previous_handlers.items():
            signal.signal(sig, handler)


if __name__ == "__main__":
    sys.exit(main())
