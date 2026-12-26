#!/bin/zsh
# Drives the app with sample data, over and over. It uses the mouse and keyboard, so leave the Mac alone while it runs.
#   scripts/ui-tests.sh                                   every test, 10 times each
#   ARMORY_REPEATS=50 scripts/ui-tests.sh testRangeTrips  one test, 50 times
set -u
cd "$(dirname "$0")/.."
only=()
for t in "$@"; do only+=("-only-testing:ArmoryAtHomeUITests/${t}"); done
log=build/ui-tests.log
mkdir -p build
common=(-project ArmoryAtHome.xcodeproj -scheme ArmoryAtHome -destination 'platform=macOS,arch=arm64' -derivedDataPath build)
xcodegen generate --quiet || exit 1
xcodebuild build-for-testing $common > $log 2>&1 || { grep -E "error:" $log; exit 1; }
TEST_RUNNER_ARMORY_REPEATS=${ARMORY_REPEATS:-10} xcodebuild test-without-building $common $only >> $log 2>&1
result=$?
grep -E "^Test Case.*(passed|failed)|: error:|^STALLS|^RESTORE|^FORM|^UPDATE" $log | sed "s|$PWD/||"
rm -rf /private/tmp/ArmoryUITest-*
exit $result
