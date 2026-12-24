#!/bin/zsh
# Builds the iPhone app for a release: ipas/<version>/PokeTracker-<version>.ipa
# "package_ios.sh debug": the same with the debug settings, PokeTracker-<version>-debug-<n>.ipa, counting up. Never for a release.
# No certificate: the tool that installs it signs it. The ad-hoc signature only carries the entitlements the widget needs.
set -e
cd "${0:A:h}/../apple"
W="$HOME/Library/Caches/PokeTracker/release"
V=$(sed -n 's/.*MARKETING_VERSION: *"\{0,1\}\([0-9.]*\).*/\1/p' project.yml | head -1)
OUT="../ipas/$V"; NAME="PokeTracker-$V"; EXTRA=()
if [ "$1" = debug ]; then
  # One above the highest, also when older ones are deleted.
  N=0; for f in "$OUT/$NAME"-debug-*.ipa(N); do n=${${f:r}##*-}; (( n > N )) && N=$n; done; N=$((N + 1))
  NAME="$NAME-debug-$N"; EXTRA=(SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG CURRENT_PROJECT_VERSION=$N)
fi
IPA="${OUT:A}/$NAME.ipa"
[ -e "$IPA" ] && { echo "$IPA exists already"; exit 1; }
rm -rf "$W/PokeTracker.xcarchive" "$W/ipa"
mkdir -p "$W/ipa/Payload" "$OUT"
[ -n "$NOGEN" ] || xcodegen generate -q
xcodebuild archive -project PokeTracker.xcodeproj -scheme PokeTracker -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$W/PokeTracker.xcarchive" -derivedDataPath "$HOME/Library/Caches/PokeTracker/dd-release" \
  CODE_SIGNING_ALLOWED=NO $EXTRA > "$W/build.log" 2>&1 || { grep "error:" "$W/build.log" | sort -u; exit 1; }
APP="$W/ipa/Payload/PokeTracker.app"; WIDGET="$APP/PlugIns/PokeTrackerWidget.appex"
ditto "$W/PokeTracker.xcarchive/Products/Applications/PokeTracker.app" "$APP"
codesign -f -s - --entitlements PokeTrackerWidget/PokeTrackerWidget.entitlements "$WIDGET" 2>/dev/null
codesign -f -s - --entitlements PokeTracker/PokeTracker.entitlements "$APP" 2>/dev/null
codesign --verify --deep --strict "$APP"
for b in "${APP}:app.louid.poketracker" "${WIDGET}:app.louid.poketracker.widget"; do
  [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "${b%:*}/Info.plist")" = "${b##*:}" ]
  [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "${b%:*}/Info.plist")" = "$V" ]
  codesign -d --entitlements - "${b%:*}" 2>/dev/null | grep -q application-groups
done
(cd "$W/ipa" && zip -qry "$IPA" Payload)
rm -rf "$W/ipa"
echo "Built $V: $IPA"
