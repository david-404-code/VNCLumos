#!/bin/bash
# Phase 0 environment check for the Mac Studio host.
# Read-only. Uses no sudo, changes no settings, requests no permissions.
# Usage: bash phase0/mac_check.sh 2>&1 | tee phase0/results/mac_check.txt

section() { printf '\n===== %s =====\n' "$1"; }
run() { printf '$ %s\n' "$*"; "$@" 2>&1; printf '[exit %s]\n' "$?"; }

section "Date"
run date -u

section "macOS and hardware"
run sw_vers
run uname -a
run sysctl -n machdep.cpu.brand_string
run sysctl -n hw.model hw.memsize

section "User and admin membership"
run id
run dseditgroup -o checkmember -m "$USER" admin

section "Session type"
echo "SSH_CONNECTION=${SSH_CONNECTION:-<unset>}"
echo "TERM_PROGRAM=${TERM_PROGRAM:-<unset>}"
run launchctl managername
run stat -f 'console owner: %Su' /dev/console
run who
# IOConsoleUsers shows every GUI session, which one is on the console, and
# whether it is a remote (Screen Sharing) session.
run sh -c "ioreg -l -d1 -n Root | grep -A2 -E 'kCGSSessionOnConsoleKey|kCGSSessionUserNameKey|kCGSSessionIDKey|kSCSecuritySessionID|kCGSessionRemoteKey|kCGSSessionLoginDoneKey' | head -80"
run sh -c "pgrep -fl 'screensharingd|ScreensharingAgent|SSMenuAgent' || echo 'no Screen Sharing processes'"

section "Displays"
run system_profiler SPDisplaysDataType

section "Toolchain"
run xcode-select -p
run clang --version
run swift --version
run xcrun --show-sdk-path
run xcrun --show-sdk-version
run xcodebuild -version
run git --version
run sh -c 'command -v cmake brew ninja pkg-config || true'

section "Network / Tailscale"
run sh -c "ifconfig | grep -E '^[a-z]|inet 100\\.' | grep -B1 'inet 100\\.' || echo 'no 100.x address found'"
for t in tailscale /Applications/Tailscale.app/Contents/MacOS/Tailscale; do
  if command -v "$t" >/dev/null 2>&1 || [ -x "$t" ]; then run "$t" status; break; fi
done

section "Device management (affects TCC)"
run profiles status -type enrollment

section "TCC probe (preflight only, never requests)"
if command -v clang >/dev/null; then
  dir=$(mktemp -d)
  clang -fobjc-arc -framework CoreGraphics -framework ApplicationServices \
    "$(dirname "$0")/probes/tcc_probe.m" -o "$dir/tcc_probe" && run "$dir/tcc_probe"
fi

echo; echo "done"
