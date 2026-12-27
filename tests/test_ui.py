#!/usr/bin/env python3
"""Popup layout and i18n text-fit checks that run without Qt or Wayland.

The script reads the real layout constants from BarWidget.qml and the
translations from i18n/*.json, then models `Style.space()` and `Style.font`
at the default font size and at larger font settings. It fails when a critical
popup label would overflow its container and get wrapped or elided.
"""

from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
QML = (ROOT / "BarWidget.qml").read_text(encoding="utf-8")
LOCALES = ("en", "pt-BR", "es")
BASE_FONT_SIZE = 12
FONT_SIZES = (12, 13, 14)

# Omarchy's KeyboardPanel/Style defaults used by the popup card.
POPUP_BORDER = 2
POPUP_PADDING = 14

# JetBrains Mono Nerd Font advances ~0.60em per glyph. Keep headroom so the
# checks stay conservative with other monospace fonts.
ADVANCE = 0.62


def js_round(value: float) -> int:
    return int(math.floor(value + 0.5))


def space(px: float, font_base: int) -> int:
    return max(1, js_round(px * font_base / BASE_FONT_SIZE))


def font_px(mult: float, font_base: int) -> int:
    return max(1, js_round(font_base * mult))


def text_width(text: str, px: int) -> float:
    return len(text) * px * ADVANCE


def search(pattern: str, text: str, description: str, flags: int = 0) -> re.Match:
    match = re.search(pattern, text, flags)
    if not match:
        raise AssertionError(f"could not find {description} in BarWidget.qml")
    return match


def load_locales() -> dict[str, dict[str, str]]:
    locales: dict[str, dict[str, str]] = {}
    for locale in LOCALES:
        path = ROOT / "i18n" / f"{locale}.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise AssertionError(f"{path} is not a JSON object")
        for key, value in data.items():
            if not isinstance(value, str) or not value.strip():
                raise AssertionError(f"{path}: {key} must be a non-empty string")
        locales[locale] = data

    reference = locales[LOCALES[0]]
    for locale in LOCALES[1:]:
        missing = sorted(set(reference) - set(locales[locale]))
        extra = sorted(set(locales[locale]) - set(reference))
        if missing or extra:
            raise AssertionError(
                f"i18n key mismatch for {locale}: missing={missing} extra={extra}"
            )
        for key in reference:
            ref_args = tuple(re.findall(r"%\d+", reference[key]))
            args = tuple(re.findall(r"%\d+", locales[locale][key]))
            if ref_args != args:
                raise AssertionError(
                    f"placeholder mismatch for {key} ({locale}): "
                    f"{args!r} != {ref_args!r}"
                )
    return locales


def layout_constants() -> dict[str, int]:
    widths = search(
        r"root\.wizardOpen \? Style\.space\((\d+)\) : Style\.space\((\d+)\)",
        QML,
        "popup width expression",
    )
    wizard_width, popup_width = (int(widths.group(1)), int(widths.group(2)))
    if (wizard_width, popup_width) != (340, 440):
        raise AssertionError(
            f"unexpected popup widths: wizard={wizard_width} normal={popup_width}"
        )

    actions = search(
        r"id: appActions[\s\S]{0,200}?width: Style\.space\((\d+)\)",
        QML,
        "appActions width",
    )
    row_spacing = search(
        r"id: rowContent[\s\S]{0,200}?spacing: Style\.space\((\d+)\)",
        QML,
        "rowContent spacing",
    )
    margins = search(
        r"id: appRowColumn[\s\S]{0,500}?anchors\.leftMargin: Style\.space\((\d+)\)"
        r"[\s\S]{0,200}?anchors\.rightMargin: Style\.space\((\d+)\)",
        QML,
        "appRowColumn margins",
    )
    name = search(
        r"width: Math\.max\(0, parent\.width - Style\.space\((\d+)\)"
        r" - Style\.space\((\d+)\) - Style\.space\((\d+)\) - appActions\.width"
        r" - parent\.spacing \* (\d+)\)",
        QML,
        "app name width formula",
    )
    status_width = search(
        r"id: statusItem[\s\S]{0,120}?width: Style\.space\((\d+)\)",
        QML,
        "statusItem width",
    )
    status_text = search(
        r"width: Style\.space\((\d+)\)\s*\n\s*textFormat: Text\.PlainText\s*"
        r"\n\s*text: root\.statusLabel",
        QML,
        "status label width",
    )
    title_idx = QML.index('text: strings.t("popup.title")')
    title_row_start = QML.rfind("Row {", 0, title_idx)
    title_row = QML[title_row_start:title_idx]
    header_spacing = search(
        r"spacing: Style\.space\((\d+)\)", title_row, "popup header spacing"
    )
    if "Style.font.heading" not in QML[title_idx:title_idx + 300]:
        raise AssertionError("popup title no longer uses Style.font.heading")
    refresh_size = search(
        r"id: refreshHeaderButton[\s\S]{0,200}?size: Style\.space\((\d+)\)",
        QML,
        "refresh header button size",
    )
    settings_size = search(
        r"id: settingsHeaderButton[\s\S]{0,200}?size: Style\.space\((\d+)\)",
        QML,
        "settings header button size",
    )

    hint_idx = QML.index('text: strings.t("popup.keyboardHint")')
    hint_block = QML[max(0, hint_idx - 400):hint_idx + 400]
    if "width: parent.width" not in hint_block or "Style.font.caption" not in hint_block:
        raise AssertionError("keyboard hint no longer spans the popup column at caption size")

    teardown_idx = QML.index('text: strings.t("popup.teardown")')
    teardown_start = QML.rfind("Rectangle {", 0, teardown_idx)
    teardown_block = QML[teardown_start:teardown_idx]
    teardown_height = search(
        r"height: Style\.space\((\d+)\)", teardown_block, "teardown button height"
    )
    if int(teardown_height.group(1)) != 28:
        raise AssertionError(
            f"teardown button height changed: {teardown_height.group(1)} (expected 28)"
        )
    if "teardownArea.containsMouse" not in teardown_block:
        raise AssertionError("teardown button lost its hover color state")

    return {
        "popup_width": popup_width,
        "actions_width": int(actions.group(1)),
        "row_spacing": int(row_spacing.group(1)),
        "row_margin": int(margins.group(1)),
        "row_margin_right": int(margins.group(2)),
        "fixed_name_1": int(name.group(1)),
        "fixed_name_2": int(name.group(2)),
        "fixed_name_3": int(name.group(3)),
        "gap_count": int(name.group(4)),
        "status_width": int(status_width.group(1)),
        "status_text_width": int(status_text.group(1)),
        "header_spacing": int(header_spacing.group(1)),
        "refresh_size": int(refresh_size.group(1)),
        "settings_size": int(settings_size.group(1)),
        "teardown_height": int(teardown_height.group(1)),
    }


def check_referenced_keys(locales: dict[str, dict[str, str]]) -> None:
    keys = set(re.findall(r'strings\.t\("([^"]+)"\)', QML))
    missing = sorted(k for k in keys if k not in locales[LOCALES[0]])
    if missing:
        raise AssertionError(f"BarWidget.qml references missing i18n keys: {missing}")


def main() -> int:
    for script in sorted((ROOT / "tests").glob("*.py")):
        compile(script.read_text(encoding="utf-8"), str(script), "exec")
    locales = load_locales()
    check_referenced_keys(locales)
    layout = layout_constants()
    worst_ratio = 0.0
    worst_label = ""

    def fit(label: str, text: str, px: int, available: float) -> None:
        nonlocal worst_ratio, worst_label
        width = text_width(text, px)
        ratio = width / available if available > 0 else float("inf")
        if ratio > worst_ratio:
            worst_ratio = ratio
            worst_label = f"{label} ({text!r})"
        if width > available:
            raise AssertionError(
                f"{label} overflows: {text!r} needs {width:.1f}px but has {available:.1f}px"
            )

    for font_base in FONT_SIZES:
        column_width = space(layout["popup_width"], font_base) - 2 * (
            max(1, space(POPUP_BORDER, font_base)) + space(POPUP_PADDING, font_base)
        )
        row_width = column_width - space(layout["row_margin"], font_base) - space(
            layout["row_margin_right"], font_base
        )
        name_width = (
            row_width
            - space(layout["fixed_name_1"], font_base)
            - space(layout["fixed_name_2"], font_base)
            - space(layout["fixed_name_3"], font_base)
            - space(layout["actions_width"], font_base)
            - layout["gap_count"] * space(layout["row_spacing"], font_base)
        )
        status_width = space(layout["status_text_width"], font_base)
        title_width = (
            column_width
            - space(layout["refresh_size"], font_base)
            - space(layout["settings_size"], font_base)
            - 2 * space(layout["header_spacing"], font_base)
        )
        caption = font_px(0.833, font_base)
        body_small = font_px(0.917, font_base)
        body = font_px(1.0, font_base)
        heading = font_px(1.333, font_base)

        if column_width <= 0 or name_width <= 0 or status_width <= 0 or title_width <= 0:
            raise AssertionError(
                f"degenerate popup layout at font base {font_base}: "
                f"column={column_width} name={name_width} status={status_width} "
                f"title={title_width}"
            )

        for locale in LOCALES:
            data = locales[locale]

            fit(f"{locale} hint @ {font_base}px", data["popup.keyboardHint"], caption, column_width)
            fit(f"{locale} title @ {font_base}px", data["popup.title"], heading, title_width)
            fit(
                f"{locale} search placeholder @ {font_base}px",
                data["popup.searchPlaceholder"],
                body_small,
                column_width,
            )
            fit(f"{locale} teardown @ {font_base}px", data["popup.teardown"], body_small, column_width)

            for key in (
                "popup.status.open",
                "popup.status.launching",
                "popup.status.missing",
                "popup.status.unknown",
                "popup.status.closed",
            ):
                fit(
                    f"{locale} {key} @ {font_base}px",
                    data[key],
                    body_small,
                    status_width,
                )

            for key, filled in (
                ("popup.setupComplete", data["popup.setupComplete"].replace("%1", "4").replace("%2", "4")),
                ("popup.setupStarting", data["popup.setupStarting"].replace("%1", "2").replace("%2", "4")),
                ("popup.launchCount", data["popup.launchCount"].replace("%1", "4")),
                ("popup.launchOnBattery", data["popup.launchOnBattery"]),
            ):
                fit(f"{locale} {key} @ {font_base}px", filled, body, column_width)

            for sample in ("Google Chrome", "Visual Studio Code"):
                fit(f"{locale} app name {sample!r} @ {font_base}px", sample, body, name_width)

    print(
        "UI layout OK: "
        f"popup={layout['popup_width']}px, teardown={layout['teardown_height']}px, "
        f"{len(LOCALES)} locales x {len(FONT_SIZES)} font sizes; "
        f"tightest={worst_label} at {worst_ratio:.0%} of available width"
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AssertionError as exc:
        print(f"UI layout check failed: {exc}", file=sys.stderr)
        sys.exit(1)
