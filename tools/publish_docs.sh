#!/bin/zsh
# Builds website/ and publishes it to GitHub Pages (branch gh-pages).
#   zsh tools/publish_docs.sh          build and publish
#   zsh tools/publish_docs.sh --build  only build and check the links
set -e
cd "${0:A:h}/.."
CACHE="${XDG_CACHE_HOME:-$HOME/Library/Caches}/PokeTracker"
VENV="$CACHE/docs-venv"
[ -d "$VENV" ] || python3 -m venv "$VENV"
"$VENV/bin/pip" install -q --disable-pip-version-check -r website/requirements.txt
export NO_MKDOCS_2_WARNING=true
"$VENV/bin/mkdocs" build -q --strict -f website/mkdocs.yml -d "$CACHE/docs-build"
echo "Built in $CACHE/docs-build"
[ "$1" = "--build" ] && exit 0
"$VENV/bin/mkdocs" gh-deploy --strict -f website/mkdocs.yml -d "$CACHE/docs-build" -m "Docs from {sha}"
