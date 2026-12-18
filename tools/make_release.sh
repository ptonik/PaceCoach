#!/bin/bash
# Builds the zip to hand to someone: the installer, No Notes and PaceCheck.
#   tools/make_release.sh            # writes dist/NoNotes-<version>.zip
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(sed -n "s/^VERSION = //p" manifest.ini | tr -d '\r')"
OUT="dist/NoNotes-$VERSION"
rm -rf "$OUT" "$OUT.zip"
mkdir -p "$OUT/PaceCoach"
cp manifest.ini icon.png PaceCoach.lua PaceCoach-main.lua README.md LICENSE "$OUT/PaceCoach/"
cp -R src sounds "$OUT/PaceCoach/"
mkdir -p "$OUT/PaceCoach/docs"
cp docs/no-notes.jpg docs/instinct-preview.png docs/driver-study.md docs/circuit-names.md "$OUT/PaceCoach/docs/"
mkdir -p "$OUT/PaceCoach/tools"
cp tools/driver-study.html "$OUT/PaceCoach/tools/"
cp -R extras/PaceCheck "$OUT/PaceCheck"
cp install/install.ps1 install/review.ps1 install/*.bat "$OUT/"
# Assemble the browser-only version. No Python or server needed to use it.
python3 - "$OUT/Review No Notes.html" "$VERSION" <<'PYTHON'
import base64, json, pathlib, sys
tools = pathlib.Path('tools')
shell = (tools / 'review.html').read_text(encoding='utf-8')
reader = (tools / 'session_reader.js').read_text(encoding='utf-8')
template = (tools / 'replay.html').read_text(encoding='utf-8')
assert template.count('/*PIT_CHAT*/') == 1
page = template.replace('/*PIT_CHAT*/',(tools / 'pit_chat.js').read_text(encoding='utf-8'))
player = base64.b64encode(page.encode('utf-8')).decode('ascii')
page = shell.replace('/*READER*/', reader).replace("/*PLAYER*/''", json.dumps(player))
page = page.replace("/*VERSION*/''", json.dumps(sys.argv[2]))
pathlib.Path(sys.argv[1]).write_text(page, encoding='utf-8')
PYTHON
printf '%s\r\n' \
  "No Notes $VERSION for Assetto Corsa (needs Content Manager and Custom Shaders Patch)" \
  "" \
  "No Notes keeps the PaceCoach folder so your controls, settings and laps still work." \
  "Use the included installer for this version. Update No Notes from GitHub.bat fetches" \
  "the main branch, which may be older than a preview build." \
  "" \
  "EASY WAY" \
  "  1. Close the game." \
  "  2. Double-click  Install No Notes.bat" \
  "     It finds Assetto Corsa, moves older PaceCoach folders out of the way and copies this one in." \
  "" \
  "BY HAND" \
  "  1. Move old PaceCoach folders out of  assettocorsa\\apps\\lua" \
  "  2. Copy the PaceCoach folder and the PaceCheck folder from here into  assettocorsa\\apps\\lua" \
  "     You must end up with  assettocorsa\\apps\\lua\\PaceCoach\\manifest.ini" \
  "" \
  "THEN" \
  "  Start a session, move the mouse to the right edge of the screen, click No Notes." \
  "  If its window stays empty, open PaceCheck from the same bar and send a screenshot of it." \
  "  PaceCoach\\README.md explains everything else." \
  "" \
  "AFTER YOUR DRIVE" \
  "  Double-click Review latest session.bat to open your newest saved session offline." \
  "  Or open Review No Notes.html and drop a .session.txt from Documents\\Assetto Corsa\\PaceCoach." \
  "  Add the matching .txt file at the same time for a saved teacher ghost." \
  "  For the optional driver study, open PaceCoach\tools\driver-study.html." \
  "  The batch launcher keeps one copy in %LOCALAPPDATA%\\PaceCoach\\Latest review.html." \
  > "$OUT/READ ME FIRST.txt"
find "$OUT" -name '.DS_Store' -delete
(cd dist && zip -qr -X "NoNotes-$VERSION.zip" "NoNotes-$VERSION")
echo "dist/NoNotes-$VERSION.zip: $(du -h "dist/NoNotes-$VERSION.zip" | cut -f1)"
