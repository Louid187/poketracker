#!/bin/zsh
# Puts the packaged Mac app (tools/package_mac.sh) into /Applications, replacing the version there. Never starts it.
#   zsh tools/install_mac.sh          the release
#   zsh tools/install_mac.sh debug    the newest debug build
set -e
cd "${0:A:h}/.."
V=$(sed -n 's/.*MARKETING_VERSION: *"\{0,1\}\([0-9.]*\).*/\1/p' apple/project.yml | head -1)
ZIP="ipas/$V/PokeTracker-macOS-$V.zip"
if [ "$1" = debug ]; then
  N=0; for f in "ipas/$V/PokeTracker-macOS-$V"-debug-*.zip(N); do n=${${f:r}##*-}; (( n > N )) && N=$n; done
  ZIP="ipas/$V/PokeTracker-macOS-$V-debug-$N.zip"
fi
APP=/Applications/PokeTracker.app
info() { /usr/libexec/PlistBuddy -c "Print $2" "$1/Contents/Info.plist"; }
[ -f "$ZIP" ] || { echo "No $ZIP: run tools/package_mac.sh first"; exit 1; }
if [ -e "$APP" ] && [ "$(info "$APP" CFBundleIdentifier)" != app.louid.poketracker ]; then echo "$APP is a different app"; exit 1; fi
if pgrep -f "^$APP/Contents/MacOS/" > /dev/null; then echo "PokeTracker is open: quit it first"; exit 1; fi
# Unpacked out of Spotlight's sight, checked, then swapped in.
W="$HOME/Library/Caches/PokeTracker/install.noindex"
rm -rf "$W"; mkdir -p "$W"
ditto -x -k "$ZIP" "$W"
[ "$(info "$W/PokeTracker.app" CFBundleIdentifier)" = app.louid.poketracker ]
[ "$(info "$W/PokeTracker.app" CFBundleShortVersionString)" = "$V" ]
codesign --verify --deep --strict "$W/PokeTracker.app"
if [ -e "$APP" ]; then mv "$APP" "$W/old.app"; fi
mv "$W/PokeTracker.app" "$APP" || { [ -e "$W/old.app" ] && mv "$W/old.app" "$APP"; exit 1; }
rm -rf "$W"
echo "Installed $V in /Applications"
