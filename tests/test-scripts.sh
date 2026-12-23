#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "1) Test generate-hypr-rules escaping and silent workspaces"
cat >"$TMP/config.json" <<'EOF'
{
  "icon": "󰊗",
  "notify": false,
  "apps": [
    {
      "name": "Example App",
      "command": ["/bin/true"],
      "class": "org.example.App",
      "workspace": 2
    },
    {
      "name": "Missing Binary",
      "command": ["/nonexistent/binary-for-test"],
      "class": "missing.class.Test",
      "workspace": 3
    },
    {
      "name": "<img src=https://example.invalid/x>Markup",
      "command": ["/bin/true"],
      "class": "markup.Test",
      "workspace": 4
    }
  ]
}
EOF

LUA_OUT="$("$ROOT/bin/generate-hypr-rules" --config "$TMP/config.json")"
grep -Fq 'o.window({ class = "^org\\.example\\.App$" }, { workspace = "2 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^missing\\.class\\.Test$" }, { workspace = "3 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^markup\\.Test$" }, { workspace = "4 silent" })' <<<"$LUA_OUT"

echo "2) Test launch-setup --dry-run"
DRY_OUT="$("$ROOT/bin/launch-setup" --config "$TMP/config.json" --dry-run --lang en)"
jq -e '.plan | length == 3' <<<"$DRY_OUT" >/dev/null
jq -e '.launched | index("Example App") != null' <<<"$DRY_OUT" >/dev/null
jq -e '.missing | index("Missing Binary") != null' <<<"$DRY_OUT" >/dev/null

echo "3) Test generate-hypr-rules --write and backup"
"$ROOT/bin/generate-hypr-rules" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
test -f "$TMP/rules.lua"
"$ROOT/bin/generate-hypr-rules" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
compgen -G "$TMP/rules.lua.bak.*" >/dev/null

echo "4) Test invalid/missing config handling"
if "$ROOT/bin/launch-setup" --config "$TMP/does-not-exist.json" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for missing config" >&2
  exit 1
fi

echo "5) Test QML plugin markup safety static check"
grep -Fq 'neutralizeMarkup' "$ROOT/BarWidget.qml"
TEXT_COUNT="$(grep -c 'Text {' "$ROOT/BarWidget.qml")"
PLAIN_COUNT="$(grep -c 'textFormat: Text.PlainText' "$ROOT/BarWidget.qml")"
test "$TEXT_COUNT" -eq "$PLAIN_COUNT"

echo "6) Test i18n JSON validity"
jq -e . "$ROOT/i18n/en.json" >/dev/null
jq -e . "$ROOT/i18n/pt-BR.json" >/dev/null

echo "All tests passed."
