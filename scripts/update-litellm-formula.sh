#!/bin/bash
# update-litellm-formula.sh
#
# Updates the Homebrew formula with the latest (or specified) version of litellm
# from PyPI.
#
# Usage:
#   ./scripts/update-litellm-formula.sh              # latest version
#   ./scripts/update-litellm-formula.sh 1.85.0        # specific version

set -euo pipefail

FORMULA="Formula/litellm.rb"
PKG="litellm"

version="${1:-}"

if [ -z "$version" ]; then
  echo "Fetching latest version from PyPI ..."
  version="$(curl -sL "https://pypi.org/pypi/$PKG/json" | python3 -c "
import sys, json
from packaging.version import Version, InvalidVersion
data = json.loads(sys.stdin.read(), strict=False)
releases = [v for v in data['releases'].keys() if data['releases'][v]]
filtered = []
for v in releases:
    try:
        ver = Version(v)
        if not ver.is_prerelease:
            filtered.append(v)
    except InvalidVersion:
        pass
filtered.sort(key=Version)
print(filtered[-1])
")"
fi

echo "Fetching sdist info for $PKG==$version ..."

# Pipe curl directly to Python to avoid shell variable corruption of control characters in JSON
url="$(curl -sL "https://pypi.org/pypi/$PKG/$version/json" | python3 -c "
import sys, json
data = json.load(sys.stdin.buffer)
sdist = [u for u in data['urls'] if u['packagetype'] == 'sdist'][0]
print(sdist['url'])
")"

sha256="$(curl -sL "https://pypi.org/pypi/$PKG/$version/json" | python3 -c "
import sys, json
data = json.load(sys.stdin.buffer)
sdist = [u for u in data['urls'] if u['packagetype'] == 'sdist'][0]
print(sdist['digests']['sha256'])
")"

if [ -z "$url" ] || [ -z "$sha256" ]; then
  echo "ERROR: could not find sdist for version $version" >&2
  exit 1
fi

echo "  url:    $url"
echo "  sha256: $sha256"
echo ""
echo "Updating $FORMULA ..."

# Update the formula — replace url and sha256 lines
sed -i '' \
  -e "s|^  url \".*\"|  url \"$url\"|" \
  -e "s|^  sha256 \".*\"|  sha256 \"$sha256\"|" \
  "$FORMULA"

echo "Done! $FORMULA updated to version $version"
echo "Run: ruby -c $FORMULA  to validate"
