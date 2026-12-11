#!/usr/bin/env bash
# Build step for the shop: copies site/ to dist/ and refuses to ship a broken page.
# Runs on GitHub's machine before anything reaches the Pi. A failure here means
# the Pi keeps serving the current version.
set -euo pipefail
cd "$(dirname "$0")/.."

rm -rf dist
mkdir dist
cp -R site/. dist/
echo "${GITHUB_SHA:-local}" > dist/version.txt

fail() { echo "BUILD FAILED: $*" >&2; exit 1; }

test -s dist/index.html || fail "site/index.html is missing"
[[ "$(head -c 4 dist/assets/nia.glb)" == "glTF" ]] || fail "assets/nia.glb is not a binary glTF file"

# Every local file the page points to must exist.
missing=0
while IFS= read -r ref; do
  [[ -z "$ref" || "$ref" == http* || "$ref" == //* || "$ref" == data:* || "$ref" == \#* ]] && continue
  [[ -e "dist/${ref%%[?#]*}" ]] || { echo "missing file: $ref" >&2; missing=1; }
done < <(grep -oE '(src|href)="[^"]*"' dist/index.html | sed -E 's/^(src|href)="(.*)"$/\2/')
while IFS= read -r ref; do
  [[ -e "dist/$ref" ]] || { echo "missing file: $ref" >&2; missing=1; }
done < <(grep -oE "fetch\('[^':]+'\)" dist/index.html | sed -E "s/fetch\('(.*)'\)/\1/")
((missing == 0)) || fail "the page points to files that are not in site/"

# The page's own script must at least parse.
if command -v node >/dev/null && command -v python3 >/dev/null; then
  tmp="$(mktemp -d)"
  python3 -I - dist/index.html "$tmp" <<'PY'
import re, sys
html = open(sys.argv[1], encoding="utf-8").read()
for i, js in enumerate(re.findall(r"<script>(.*?)</script>", html, re.S)):
    open(f"{sys.argv[2]}/inline{i}.js", "w", encoding="utf-8").write(js)
PY
  for f in "$tmp"/*.js; do [[ -e "$f" ]] && { node --check "$f" || fail "the page's script has a syntax error"; }; done
  rm -rf "$tmp"
fi

echo "Build OK: $(du -sh dist | cut -f1) in dist/"
