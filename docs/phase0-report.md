# Phase 0 report

Status: **draft**. Mac checks ran on 2026-12-14; raw (redacted) output is in
`phase0/results/mac_check.txt` and `phase0/results/vdisplay_probe.txt`. The VNC
baseline is still **pending**.

## 1. Mac environment checks

Run on the Mac Studio, in Dave's user account, without sudo:

```sh
bash phase0/mac_check.sh 2>&1 | tee phase0/results/mac_check.txt
```

The script is read-only. It requests no permission and changes no setting.

| Check | Result (from `phase0/results/mac_check.txt`) |
|---|---|
| macOS | 27.2 (build 26B118), Apple M5 Max, 48 GB |
| Admin rights | `lumos` is **not** in `admin` (`dseditgroup` exit 67) |
| Toolchain | Command Line Tools only: Apple clang 21.0.0, Swift 6.4.2, SDK 27.2. **No Xcode** (`xcodebuild` fails). Homebrew and a user-local cmake exist |
| Session type | `lumos` is an Aqua GUI session with `kCGSSessionOnConsoleKey=No`. Another user owns `/dev/console`; a third user is also logged in. Screen Sharing daemons are running |
| Displays | `lumos` sees one 3440x1440 display (ID 26); `system_profiler` lists **no monitor**, so it is most likely the Screen Sharing virtual display of this session (not confirmed) |
| Tailscale | Mac is online on the tailnet; neither the OnePlus nor the Windows PC is in its peer list yet |
| MDM | Not enrolled (no DEP, no MDM) |
| TCC (preflight) | Screen Recording: not granted. Accessibility: not granted (for the app the check ran under) |

### Can Screen Recording and Accessibility be granted without admin?

What I expect, not yet tested on this Mac:

- Measured: the Mac is not MDM-managed, and `lumos` has neither grant yet.
- **Reported by Dave (2026-12-14): macOS asks for an admin when `lumos` tries
  to grant Screen Recording.** So no screen capture host (Sunshine, Lumen or
  our own) can run in `lumos` without an admin approving it once.
- Earlier expectation, now contradicted for this Mac: a **standard user can grant Screen Recording and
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

`phase0/probes/vdisplay_probe.m` separates these. **Result:** display ID 31 was
created and `applySettings` returned YES, but it never appeared in
`CGGetOnlineDisplayList` during 5 s of run-loop pumping. That rules out causes 2
and 3 and leaves the non-console session as the most likely cause (strong
evidence, not proof: proof would be the same probe succeeding with `lumos` on
the console).

**Conclusion: no virtual display in the `lumos` session.** Anything that relies
on CGVirtualDisplay, including Lumen's automatic virtual display, must be
switched off or patched out for this Mac.

**New risk:** the only display `lumos` sees is probably the one Screen Sharing
provides for this background session. If it disappears when no VNC client is
connected, ScreenCaptureKit has nothing to capture. This must be tested first
in Phase 1: capture with a VNC client connected, then with none.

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

The Mac Studio has no physical monitor (only a 3440x1440 virtual screen), so
the Mac side cannot be filmed directly. Method instead, using two clocks:

1. On the Mac, open `tools/timer.html` in the session that VNC shows.
2. On the client, open the VNC view and, beside it, a local copy of
   `tools/timer.html` in a browser.
3. Film the client screen (phone slow-motion, 240 fps), so client display
   latency is included. Latency = local reading - Mac reading, read in the same
   video frame, for at least 10 frames spread over 30 s. Report median and max.
4. Clock offset: both machines sync over NTP, which typically leaves a few ms
   of offset. Record `sntp -d time.apple.com` (Mac) and `w32tm /stripchart
   /computer:time.windows.com /samples:3` (Windows) right before filming, and
   correct the readings by the difference. Repeat with the roles swapped if the
   offset is above 5 ms.

Readings go into `phase0/results/vnc_baseline.csv`
(`sample,mac_ms,client_ms,delta_ms`). Result: **pending** (needs Dave to film;
it cannot be measured from a cloud session).

## 5. Permission blocker and the paths that stay within the rules

Screen Recording (and later Accessibility, for input) need an admin on this
Mac. Working around TCC is out of scope. That leaves:

1. **An admin approves once (recommended).** The Mac's admin grants Screen
   Recording and Accessibility to our host `.app` in `lumos`'s settings. For the
   grant to survive rebuilds, the app needs a stable code signature: a
   self-signed code-signing certificate in `lumos`'s login keychain (no admin
   needed to create it) keeps the same identity, while plain ad-hoc signing
   changes with every build and would need a new approval each time.
2. **Stay on built-in Screen Sharing (no new permissions).** It is a system
   service that already has access. We can only tune the clients (encoding,
   colour depth, scaling, a faster VNC client on Windows/Android). This will
   not reach 1080p60 under 80 ms; the baseline tells us how far off it is.

Everything else in this report (reuse-first spike, no virtual display) assumes
path 1.

**Decision input (2026-12-14):** Dave does not have the admin password and the
admin cannot approve. **Path 1 is therefore closed on this Mac; path 2 is the
only allowed path** until that changes. The reuse/build options in sections 2
and 3 are on hold.

## 6. What is needed to finish Phase 0

- Mac checks: done (section 1).
- Path decided by circumstance: path 2 (tune built-in Screen Sharing / VNC).
- Dave films the VNC baseline once (section 4).
