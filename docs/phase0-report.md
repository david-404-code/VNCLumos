# Phase 0 report

Status: **draft**. Research is done. Every Mac measurement below is **pending**
until it runs on the Mac Studio and its raw output is committed under
`phase0/results/`. Nothing here is claimed as measured until that output exists.

## 1. Mac environment checks

Run on the Mac Studio, in Dave's user account, without sudo:

```sh
bash phase0/mac_check.sh 2>&1 | tee phase0/results/mac_check.txt
```

The script is read-only. It requests no permission and changes no setting.

| Check | How | Result |
|---|---|---|
| macOS version | `sw_vers` | pending |
| Admin rights | `dseditgroup -o checkmember -m $USER admin` | pending |
| Toolchain | `clang`, `swift`, `xcrun --show-sdk-version`, `xcodebuild` | pending (clang known to work) |
| Session type | `ioreg` IOConsoleUsers (console vs. remote vs. background session), `/dev/console` owner, `launchctl managername` | pending |
| Displays | `system_profiler SPDisplaysDataType` | pending (3440x1440 expected) |
| Tailscale | 100.x interface, `tailscale status` | pending |
| MDM enrollment | `profiles status -type enrollment` | pending |
| Screen Recording / Accessibility already granted? | `phase0/probes/tcc_probe.m` (preflight only) | pending |

### Can Screen Recording and Accessibility be granted without admin?

What I expect, not yet tested on this Mac:

- Expectation (unsourced): on an unmanaged Mac, a **standard user can grant Screen Recording and
  Accessibility to apps for their own account** in System Settings. The
  padlock admin prompt applies to system-wide settings, not these per-user TCC
  entries. To be confirmed on this Mac by granting to a test app bundle.
- If the Mac is **MDM-managed**, a profile can block or pre-decide these grants.
  The `profiles` check above shows that.
- On **macOS 26.1 (Tahoe)**, plain CLI executables do not appear in the Screen
  Recording list, although the prompt still works; Apple DTS calls this a bug
  ([forum thread](https://developer.apple.com/forums/thread/807898)). The host
  should therefore ship as a signed `.app` bundle (ad-hoc signed is enough for
  local use), so it has a stable TCC identity. This is the supported path, not a
  workaround.
- If the host is launched from Terminal or Claude, TCC charges the grant to that
  parent app. The real host must be launched as its own app.

### CGVirtualDisplay finding

Most likely causes for "ID returned, never in `CGGetOnlineDisplayList`, mirror
error 1001", in order:

1. **No window-server session** for the process (ssh, background or non-console
   session). The `virtualdisplay` Go package docs list this as the usual cause
   ([pkg.go.dev](https://pkg.go.dev/github.com/go-macos/virtualdisplay)).
2. **Settings rejected** (`applySettings` returns NO): empty mode list, or a
   mode larger than `maxPixelsWide/High`.
3. **Object released / process exited** before the window server published it,
   or no run loop on the queue given to the descriptor.

`phase0/probes/vdisplay_probe.m` separates these: it logs `applySettings`, pumps
the main run loop and lists online displays every second for 5 s. Run it once
from a Terminal in the console GUI session and compare with the session-type
output. Result: **pending**.

If it does not work in Dave's session, the host captures the real 3440x1440
display and the encoder scales to 1920x1080 (letterboxed or cropped to 16:9;
choice for Phase 1).

## 2. Existing options

| Option | Mac host | Android client | Windows portable client | Fit |
|---|---|---|---|---|
| **Sunshine** (LizardByte) + Moonlight | Exists, but macOS support has been rough: broken installs on Apple Silicon through 2025, prebuilt Homebrew bottles only since Jan 2026 ([discussion #777](https://github.com/orgs/LizardByte/discussions/777)). Homebrew itself usually needs admin to install. | Moonlight Android, mature | `MoonlightPortable-x64` zip ([releases](https://github.com/moonlight-stream/moonlight-qt/releases), [Chocolatey listing](https://community.chocolatey.org/packages/moonlight-qt.portable)) | Medium |
| **Lumen** (Sunshine fork for Apple Silicon) + Moonlight | ScreenCaptureKit, VideoToolbox H.264/HEVC, automatic CGVirtualDisplay, keyboard/mouse; GPLv3; reports ~15 ms encode at 1080p60 on M4. Only ~20 commits and no releases ([repo](https://github.com/trollzem/Lumen)). | Moonlight | Moonlight portable | High on paper, immature |
| **Apollo** / Artemis | Windows host only ([repo](https://github.com/ClassicOldSong/Apollo)) | Artemis has clipboard sync, but only with an Apollo host | n/a | Not usable |
| **RustDesk** | Works on macOS, but tuned for remote support (relay, software codecs by default), not 60 fps low latency | Yes | Portable exe exists | Low for this target |
| **Parsec**, Jump Desktop | Good latency, but closed source | Yes | Yes | Out of scope (not open source) |

Gaps if reusing Moonlight: **no clipboard sync** in stock Moonlight (Phase 4),
pairing and transport are GameStream's, and binding only to the Tailscale
interface depends on the host's bind options (to be checked in the host's source).

## 3. Recommendation: reuse-first spike, then decide

1. **Phase 1a, timeboxed to one session:** build Lumen from source in Dave's
   account (no Homebrew if it needs admin), package as an `.app`, grant
   Screen Recording and Accessibility as a standard user, and stream to Moonlight
   portable on Windows over Tailscale. Measure with the filmed timer.
2. **If it meets 1080p60 under 80 ms**, the project becomes host packaging,
   Tailscale-only binding, and a small clipboard add-on. Most of the brief is
   covered by mature clients.
3. **If it fails** (permissions, stability, latency or code quality), build our
   own host per the brief, with our own versioned protocol, and reuse Lumen's
   ScreenCaptureKit + VideoToolbox code as reference (GPLv3 obliges our host to
   be GPLv3 if we copy code from it).

I recommend this order because Moonlight's clients alone would save most of
Phases 1, 3 and parts of 4, and a one-session test is cheap compared with
writing two clients. The cost is that we adopt GameStream as "the protocol"
instead of specifying our own; that is your call.

## 4. VNC latency baseline

Method (glass-to-glass, as in the brief):

1. On the Mac, open `tools/timer.html` full screen.
2. On the Windows laptop (and later the phone), open the current VNC session
   showing that window.
3. Film the Mac monitor and the client screen in one shot with the phone's
   slow-motion mode (240 fps).
4. For at least 10 video frames spread over 30 s, read both timers. Latency =
   Mac reading − client reading. Report median and max.

Readings go into `phase0/results/vnc_baseline.csv`
(`sample,mac_ms,client_ms,delta_ms`). Result: **pending** (needs Dave to film;
it cannot be measured from a cloud session).

## 5. What is needed to finish Phase 0

- Remote Control (or a Terminal) on the Mac Studio to run `mac_check.sh` and the
  virtual-display probe, and commit their raw output.
- Dave films the VNC baseline once.
- Then this report gets the results filled in and the recommendation confirmed
  or changed.
