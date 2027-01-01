#!/usr/bin/env bash
# Builds the iPhone app in Ubuntu; with "install" it also goes on the connected iPhone. As root:
#   wsl -d Ubuntu-24.04 -u root -- bash /mnt/c/Fig/projects/Nubi/versions/G/phone/ios/build.sh install
set -euo pipefail
export PATH=/opt/swift/usr/bin:$PATH
here=$(cd "$(dirname "$0")" && pwd); work=/root/work/Nubi
mkdir -p $work; rm -rf $work/Sources; cp -r "$here"/{Sources,Package.swift,xtool.yml,Info.plist,Icon.png} $work/
cd $work; xtool dev build --ipa 2>&1 | grep -E 'error|warning: (var|unused|init)|Compiling failed|complete|Wrote' | sort -u | head -40
test "${PIPESTATUS[0]}" = 0
[ "${1:-}" != install ] || bash "$here/../../spikes/phone-build/on_iphone.sh" xtool install --usb $work/xtool/Nubi.ipa 2>&1 | tr '\r' '\n' | tail -2
