#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/state" "$TMP/runtime"
chmod 700 "$TMP/runtime"
cat >"$TMP/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$NOTIFY_LOG"
EOF
chmod +x "$TMP/bin/notify-send"
export NOTIFY_LOG="$TMP/notifications.log"
export PATH="$TMP/bin:$PATH"
export XDG_STATE_HOME="$TMP/state"
export XDG_RUNTIME_DIR="$TMP/runtime"
LAUNCH="$ROOT/bin/launch-setup"
GEN="$ROOT/bin/generate-hypr-rules"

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
    },
    {
      "name": "Google Chrome",
      "command": ["/bin/true"],
      "class": "google-chrome",
      "workspace": "5 silent"
    },
    {
      "name": "Steam Deck",
      "command": ["/bin/true"],
      "class": "Steam Deck",
      "workspace": 6
    },
    {
      "name": "Evil\n-- injected",
      "command": ["/bin/true"],
      "class": "evil.Test",
      "workspace": 7
    },
    { "name": "Zero WS", "command": ["/bin/true"], "class": "zero.Class", "workspace": 0 },
    { "name": "Negative WS", "command": ["/bin/true"], "class": "negative.Class", "workspace": -1 },
    { "name": "Bool WS", "command": ["/bin/true"], "class": "bool.Class", "workspace": true },
    { "name": "Object WS", "command": ["/bin/true"], "class": "object.Class", "workspace": {"a": 1} },
    { "name": "Null WS", "command": ["/bin/true"], "class": "null.Class", "workspace": null },
    { "name": "Float WS", "command": ["/bin/true"], "class": "float.Class", "workspace": 2.5 }
  ]
}
EOF

LUA_OUT="$("$GEN" --config "$TMP/config.json")"
grep -Fq 'o.window({ class = "^org\\.example\\.App$" }, { workspace = "2 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^missing\\.class\\.Test$" }, { workspace = "3 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^markup\\.Test$" }, { workspace = "4 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^google-chrome$" }, { workspace = "5 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^Steam Deck$" }, { workspace = "6 silent" })' <<<"$LUA_OUT"
! grep -Fq '5 silent silent' <<<"$LUA_OUT"
! grep -Fq -- '^-- injected' <<<"$LUA_OUT"
for invalid in zero.Class negative.Class bool.Class object.Class null.Class float.Class; do
  if grep -Fq "$invalid" <<<"$LUA_OUT"; then
    echo "invalid workspace class leaked into rules: $invalid" >&2
    exit 1
  fi
done

echo "2) Test launch-setup --dry-run"
DRY_OUT="$("$LAUNCH" --config "$TMP/config.json" --dry-run --lang en)"
jq -e '.plan | length == 12' <<<"$DRY_OUT" >/dev/null
jq -e '.launched | index("Example App") != null' <<<"$DRY_OUT" >/dev/null
jq -e '.missing | index("Missing Binary") != null' <<<"$DRY_OUT" >/dev/null
test ! -e "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
test ! -s "$NOTIFY_LOG"

echo "3) Test generate-hypr-rules --write and backup"
"$GEN" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
test -f "$TMP/rules.lua"
"$GEN" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
compgen -G "$TMP/rules.lua.bak.*" >/dev/null
luac -p "$TMP/rules.lua"

echo "4) Test tray-aware open detection and process-only fallback"
cat >"$TMP/tray.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Tray App", "command": ["/bin/true"], "class": "definitely-no-window-tray-xyz", "process": "bash", "workspace": 7 },
    { "name": "Process Only", "command": ["/bin/true"], "process": "bash", "workspace": 8 },
    { "name": "No Class No Process", "command": ["/bin/true"], "workspace": 9 }
  ]
}
EOF
TRAY_OUT="$("$LAUNCH" --config "$TMP/tray.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Tray App") | .action == "launch"' <<<"$TRAY_OUT" >/dev/null
jq -e '.already | index("Process Only") != null' <<<"$TRAY_OUT" >/dev/null
jq -e '.plan[] | select(.name == "No Class No Process") | .action == "launch"' <<<"$TRAY_OUT" >/dev/null

echo "5) Test launch grace state prevents duplicate clicks"
cat >"$TMP/grace.json" <<'EOF'
{
  "notify": false,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Grace App", "command": ["/bin/true"], "class": "definitely-no-window-grace-xyz", "workspace": 10 }
  ]
}
EOF
GRACE_DRY="$("$LAUNCH" --config "$TMP/grace.json" --dry-run --lang en)"
jq -e '.plan[0].action == "launch"' <<<"$GRACE_DRY" >/dev/null
test ! -e "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
"$LAUNCH" --config "$TMP/grace.json" --lang en
test -s "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
test "$(stat -c %a "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json")" = "600"
GRACE_DRY2="$("$LAUNCH" --config "$TMP/grace.json" --dry-run --lang en)"
jq -e '.plan[0].action == "skip" and .plan[0].reason == "already_launching"' <<<"$GRACE_DRY2" >/dev/null
jq -e '.launched | length == 0' <<<"$GRACE_DRY2" >/dev/null
jq -e '.already | length == 0' <<<"$GRACE_DRY2" >/dev/null
sed 's/"launchGraceSeconds": 60/"launchGraceSeconds": 0/' "$TMP/grace.json" >"$TMP/grace0.json"
GRACE0_DRY="$("$LAUNCH" --config "$TMP/grace0.json" --dry-run --lang en)"
jq -e '.plan[0].action == "launch"' <<<"$GRACE0_DRY" >/dev/null

echo "6) Test invalid/missing config handling and notify: false"
: >"$NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/does-not-exist.json" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for missing config" >&2
  exit 1
fi
if "$LAUNCH" --config "$TMP/does-not-exist.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for missing config" >&2
  exit 1
fi
test -s "$NOTIFY_LOG"

cat >"$TMP/bad-notify.json" <<'EOF'
{ "notify": false, "apps": "not-an-array" }
EOF
: >"$NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/bad-notify.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for invalid apps" >&2
  exit 1
fi
test ! -s "$NOTIFY_LOG"

cat >"$TMP/bad-json.json" <<'EOF'
{ "notify": false, "apps": [
EOF
: >"$NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/bad-json.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for malformed JSON" >&2
  exit 1
fi
test ! -s "$NOTIFY_LOG"

echo "7) Test QML plugin markup and icon safety static checks"
grep -Fq 'neutralizeMarkup' "$ROOT/BarWidget.qml"
grep -Fq 'sanitizeIcon' "$ROOT/BarWidget.qml"
TEXT_COUNT="$(grep -c 'Text {' "$ROOT/BarWidget.qml")"
PLAIN_COUNT="$(grep -c 'textFormat: Text.PlainText' "$ROOT/BarWidget.qml")"
test "$TEXT_COUNT" -eq "$PLAIN_COUNT"

echo "8) Test i18n JSON validity"
for file in "$ROOT"/i18n/*.json; do
  jq -e . "$file" >/dev/null
done
jq -e 'has("tooltip.default") | not' "$ROOT/i18n/en.json" >/dev/null
jq -e 'has("popup.hint") | not' "$ROOT/i18n/pt-BR.json" >/dev/null

echo "All tests passed."
