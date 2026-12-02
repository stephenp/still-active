#!/usr/bin/env bash
# Renders docs/marketing/hero.html to docs/images/hero.png (2x) with headless Chrome.
set -euo pipefail
cd "$(dirname "$0")/.."
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
  --window-size=1280,680 --screenshot="$PWD/docs/images/hero.png" \
  "file://$PWD/docs/marketing/hero.html" 2>/dev/null
echo "Wrote docs/images/hero.png"
