#!/bin/zsh
# Builds the Mac app for a release: ipas/<version>/PokeTracker-macOS-<version>.zip
# "package_mac.sh debug": the same with the debug settings, numbered like the newest iPhone debug build, or "debug <n>". Never for a release.
# Built inside a .noindex folder and removed afterwards, so Spotlight only ever finds the installed app.
set -e
cd "${0:A:h}/../apple"
W="$HOME/Library/Caches/PokeTracker/release-mac.noindex"
V=$(sed -n 's/.*MARKETING_VERSION: *"\{0,1\}\([0-9.]*\).*/\1/p' project.yml | head -1)
OUT="../ipas/$V"; NAME="PokeTracker-macOS-$V"; EXTRA=()
if [ "$1" = debug ]; then
  N=${2:-0}; [ $N -gt 0 ] || for f in "$OUT/PokeTracker-$V"-debug-*.ipa(N); do n=${${f:r}##*-}; (( n > N )) && N=$n; done
  NAME="$NAME-debug-$N"; EXTRA=(SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG CURRENT_PROJECT_VERSION=$N)
fi
ZIP="$OUT/$NAME.zip"
[ -e "$ZIP" ] && { echo "$ZIP exists already"; exit 1; }
mkdir -p "$W" "$OUT"
xcodegen generate -q
xcodebuild build -project PokeTracker.xcodeproj -scheme PokeTrackerMac -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$W/dd" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO $EXTRA > "$W/build.log" 2>&1 || { grep "error:" "$W/build.log" | sort -u; exit 1; }
APP="$W/dd/Build/Products/Release/PokeTracker.app"
P="$APP/Contents/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$P")" = app.louid.poketracker ]
[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$P")" = "$V" ]
codesign --verify --deep --strict "$APP"
for a in arm64 x86_64; do lipo -archs "$APP/Contents/MacOS/PokeTracker" | grep -qw $a; done
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
[ "$1" = "--keep" ] || rm -rf "$W/dd"
echo "Built $V: ${ZIP:A}"
