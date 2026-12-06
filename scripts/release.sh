#!/bin/zsh
# Builds a release DMG and publishes it as a GitHub release.
# Usage: scripts/release.sh 1.0.0 [--dry-run]
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=${1:?Usage: scripts/release.sh <version> [--dry-run]}
DRY_RUN=${2:-}
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version must look like 1.2.3" >&2; exit 1; }

if [[ -n "$(git status --porcelain)" ]]; then echo "Commit or stash your changes first." >&2; exit 1; fi
if [[ "$(git branch --show-current)" != "main" ]]; then echo "Release from main." >&2; exit 1; fi
grep -q "^## $VERSION\$" CHANGELOG.md || { echo "Add a '## $VERSION' section to CHANGELOG.md first." >&2; exit 1; }

# Version numbers
BUILD=$(( $(sed -n 's/^ *CURRENT_PROJECT_VERSION: *\([0-9]*\).*/\1/p' project.yml) + 1 ))
sed -i '' -E "s/^( *MARKETING_VERSION: ).*/\1$VERSION/; s/^( *CURRENT_PROJECT_VERSION: ).*/\1$BUILD/" project.yml
xcodegen generate --quiet

# Test and build
swift test --package-path Packages/ArmoryKit
rm -rf build/Build/Products/Release
# Keep this Mac's folder paths out of the app: map them to "." and strip debug symbols.
ROOT="$(pwd -P)"
xcodebuild -project ArmoryAtHome.xcodeproj -scheme ArmoryAtHome -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build build -quiet \
  OTHER_SWIFT_FLAGS="\$(inherited) -file-prefix-map $ROOT=." \
  DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=non-global COPY_PHASE_STRIP=YES
APP="build/Build/Products/Release/Armory At Home.app"
codesign --verify --deep "$APP"
# Refuse to ship a build that still names a folder on this Mac.
if LC_ALL=C grep -qa "$HOME" "$APP/Contents/MacOS/Armory At Home"; then
  echo "The app still contains a path from this Mac. Not releasing." >&2
  exit 1
fi

# DMG with an Applications shortcut
mkdir -p dist
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="dist/ArmoryAtHome-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Armory At Home" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG" -quiet
rm -rf "$STAGE"
echo "Built $DMG"

if [[ "$DRY_RUN" == "--dry-run" ]]; then
  git checkout -- project.yml ArmoryAtHome.xcodeproj
  echo "Dry run: version bump reverted, nothing committed or published."
  exit 0
fi

NOTES=$(mktemp)
awk -v v="## $VERSION" '$0==v{f=1;next} /^## /{f=0} f' CHANGELOG.md > "$NOTES"
git add project.yml ArmoryAtHome.xcodeproj
git commit -m "Release $VERSION"
git tag -a "v$VERSION" -m "Armory At Home $VERSION"
git push && git push origin "v$VERSION"
gh release create "v$VERSION" "$DMG" --title "Armory At Home $VERSION" --notes-file "$NOTES"
rm -f "$NOTES"
echo "Released v$VERSION"
