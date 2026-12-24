"""Shared constants and validators for the Workspace Launcher helper scripts.

`bin/generate-hypr-rules` and `bin/launch-setup` are standalone Python scripts,
but they must agree on the configuration schema limits and window selectors.
Keep those definitions here so validation cannot drift between the two.
"""

from __future__ import annotations

import os
import re
import shutil
from pathlib import Path

MAX_APPS = 32
MAX_PROFILES = 16
MAX_SCENES = 16
MAX_NAME_LEN = 80
MAX_PROFILE_NAME_LEN = 40
MAX_MATCH_TITLE_LEN = 120
MAX_ALIASES = 32
MAX_ALIAS_LEN = 120
MAX_WORKSPACE_LEN = 64
MAX_CONFIG_BYTES = 1_048_576
MAX_ARG_LEN = 512
MAX_ARGS = 32
MAX_KEYBIND_LEN = 64
MIN_ENFORCE_TIMEOUT_SECONDS = 1.0
MAX_ENFORCE_TIMEOUT_SECONDS = 30.0

# Version of the workspace-launcher.json schema. Configs without a
# `configVersion` field are treated as version 1 (legacy). `schemaVersion` in
# manifest.json is the plugin manifest schema and is unrelated to this value.
CURRENT_CONFIG_VERSION = 1


def config_home() -> Path:
    raw = os.environ.get("XDG_CONFIG_HOME", "")
    if raw:
        candidate = Path(raw).expanduser()
        if candidate.is_absolute():
            return candidate
    return Path.home() / ".config"


DEFAULT_CONFIG = config_home() / "omarchy" / "workspace-launcher.json"


def executable_exists(binary: str) -> bool:
    if "/" in binary:
        return os.path.isfile(binary) and os.access(binary, os.X_OK)
    return shutil.which(binary) is not None


def normalize_workspace(value: object) -> str:
    if isinstance(value, bool) or value is None:
        return ""
    if isinstance(value, int):
        return str(value) if value >= 1 else ""
    if isinstance(value, str):
        workspace = value.strip()
        if not workspace or len(workspace) > MAX_WORKSPACE_LEN:
            return ""
        if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in workspace):
            return ""
        return workspace
    return ""


def normalize_monitor(value: object) -> str:
    if not isinstance(value, str):
        return ""
    monitor = value.strip()
    return monitor if re.fullmatch(r"[A-Za-z0-9_.:-]{1,64}", monitor) else ""


def normalize_layout_pair(value: object, positive: bool) -> list[int] | None:
    if not isinstance(value, list) or len(value) != 2:
        return None
    pair = []
    for item in value:
        if isinstance(item, bool) or not isinstance(item, int):
            return None
        if positive and not 1 <= item <= 16384:
            return None
        if not positive and not -32768 <= item <= 32768:
            return None
        pair.append(item)
    return pair


def normalize_fullscreen(value: object) -> bool | int | None:
    if isinstance(value, bool):
        return value
    if isinstance(value, int) and value in (0, 1, 2, 3):
        return value
    return None


def normalize_match_title(value: object) -> str:
    if not isinstance(value, str):
        return ""
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in value):
        return ""
    if not value.strip() or len(value) > MAX_MATCH_TITLE_LEN:
        return ""
    return value


def normalize_class_value(value: object) -> str:
    if not isinstance(value, str):
        return ""
    text = value.strip()
    if not text or len(text) > MAX_ALIAS_LEN:
        return ""
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in text):
        return ""
    return text


def normalize_aliases(value: object, validator) -> list[str]:
    if not isinstance(value, list):
        return []
    aliases: list[str] = []
    for item in value[:MAX_ALIASES]:
        clean = validator(item)
        if clean and clean not in aliases:
            aliases.append(clean)
    return aliases


def strict_profile_name(value: object) -> str:
    if not isinstance(value, str):
        return ""
    name = value.strip()
    if not name or len(name) > MAX_PROFILE_NAME_LEN:
        return ""
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in name):
        return ""
    return name


def class_selectors(app: dict) -> list[str]:
    selectors: list[str] = []
    for candidate in [app.get("class", ""), *app.get("classAliases", []), app.get("initialClass", "")]:
        if isinstance(candidate, str) and candidate and candidate not in selectors:
            selectors.append(candidate)
    return selectors


def title_selectors(app: dict) -> list[str]:
    selectors: list[str] = []
    for candidate in [app.get("matchTitle", ""), *app.get("titleAliases", [])]:
        if isinstance(candidate, str) and candidate and candidate not in selectors:
            selectors.append(candidate)
    return selectors


def has_window_selector(app: dict) -> bool:
    return bool(class_selectors(app)) or bool(title_selectors(app))
