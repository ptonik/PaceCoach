#!/bin/bash
# Builds the browser replay: one self-contained HTML page showing a simulated
# coaching session with the app's real HUD output and voice clips.
#   tools/make_replay.sh [out.html] [laps]
#   tools/make_replay.sh out.html --session <file.session.txt> [--combo <file.txt>]   # a real session
# Needs luajit, ffmpeg and python3. The game does not need any of this.

set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/replay.html}"
LAPS="${2:-30}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [ "${2:-}" = "--session" ]; then
  shift
  luajit tools/make_replay.lua "$TMP/replay.json" "$@"
else
  luajit tools/make_replay.lua "$TMP/replay.json" "$LAPS"
fi

# The voice clips as small MP3s, so the page can speak.
mkdir -p "$TMP/mp3"
for f in sounds/*.wav; do
  ffmpeg -loglevel error -y -i "$f" -ac 1 -ar 22050 -b:a 40k "$TMP/mp3/$(basename "$f" .wav).mp3"
done

python3 - "$TMP" "$OUT" <<'PY'
import base64, json, os, sys
tmp, out = sys.argv[1], sys.argv[2]
with open(os.path.join(tmp, 'replay.json'), encoding='utf-8') as src:
    data = json.load(src)
audio = {}
for name in sorted(os.listdir(os.path.join(tmp, 'mp3'))):
    raw = open(os.path.join(tmp, 'mp3', name), 'rb').read()
    audio[name[:-4]] = 'data:audio/mpeg;base64,' + base64.b64encode(raw).decode()
def embed(obj):
    # Keep data as JSON even when a label contains a closing script tag.
    return json.dumps(obj, separators=(',', ':'), allow_nan=False).replace('<', '\\u003c')

with open('tools/replay.html', encoding='utf-8') as src:
    template = src.read()
with open('tools/pit_chat.js', encoding='utf-8') as chat:
    assert template.count('/*PIT_CHAT*/') == 1
    before, rest = template.replace('/*PIT_CHAT*/', chat.read()).split('/*REPLAY*/null')
    middle, after = rest.split('/*AUDIO*/null')
page = before + embed(data) + middle + embed(audio) + after
os.makedirs(os.path.dirname(out) or '.', exist_ok=True)
with open(out, 'w', encoding='utf-8') as dst:
    dst.write(page)
print('%s: %.1f MB' % (out, len(page) / 1e6))
PY
