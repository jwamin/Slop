# cleaned-my-tv

How the living-room Sony TV was debloated and given a new launcher with
[CleanYourTV](https://github.com/Gathin23/cleanyourtv), plus the backups needed to put it back.

**Personal identifiers are redacted.** This TV's serial number, Android ID, Bluetooth address, LAN IP and
local paths are replaced with placeholders (`REDACTED_*`, `<tv-ip>`, `~`) throughout, including in `backup/`
and `recovery/`. The TV's address is never stored in the repo: set it in your shell (`export TV_HOST=<tv-ip>`) or in
a local `.env` file, which is git-ignored. There are no CI workflows here, so there are no GitHub secrets to
set; if you add one that talks to a TV, keep the address and any key in GitHub Actions secrets.

## The TV

| | |
|---|---|
| Model | Sony XR-48A90K (reports as `BRAVIA 4K VH21`, device `BRAVIA_VH21`) |
| OS | Google TV, Android 12 (SDK 31) |
| Build | `BRAVIA_VH21_M_UC-user 12 STT2.230505.001.S136 682241` (US firmware) |
| Network | Wi-Fi, IP `<tv-ip>` (DHCP; check the router if it moves) |
| ADB | Network debugging on port 5555 (not Wireless debugging) |
| Nearest upstream list | `upstream/cleanyourtv/examples/sony-bravia-4k-vh21-us`, same build exactly |

## What was done (2026-11-23)

1. **Backup** of the untouched TV → `backup/` (package lists, `getprop`, global/secure/system settings,
   display size, Home resolver, Wi-Fi owner).
2. **Debloat**: 29 packages disabled with `pm disable-user --user 0`, nothing uninstalled, in six batches
   with a screenshot after each (`lists/batch1.txt` … `batch6.txt`, all together in `lists/applied.txt`):
   - 1: Samba TV ACR, Qterics agent, Sony remote-support / IDD / bug report, Google Feedback
   - 2: demo mode, Sony promos, help tiles
   - 3: Google TV setup wizard (`setupwraith`), see Wi-Fi gotcha below
   - 4: BRAVIA CAM (gestures, camera fw update, camera settings, distance alert)
   - 5: voice assistant, AirPlay, HomeKit, DLNA
   - 6: Netflix, YouTube, Prime Video, Disney+ (not used on this TV)
   - Kept on purpose: firmware updates, TV/HDMI/tuner/input services (`com.sony.dtv.tvx`,
     `tvinput.*`, `tvapi`, Bravia Sync), keyboard, Play Store/Services, Netflix partner service.
3. **Launcher**: the reference launcher `com.gathin.tvhome` built from the upstream submodule (`upstream/cleanyourtv`) with
   `launcher/config.patch` applied, installed as Home; stock Google TV Home (`launcherx`) disabled.
   Live TV = `com.sony.dtv.tvx` (hidden from the grid, reached via Inputs). After: `shots/07-after-batch6.png`.
4. **Reboot check**: Home came back on the new launcher, nothing re-enabled (`lists/disabled-*-reboot.txt`).
   TV boots to Home, not Live TV. `lists/disabled-now.txt` is the final state: 29 + `launcherx` + the two
   `b2b` packages Sony ships disabled.
5. **Remote remap**: every streaming button switches to the Apple TV. Confirmed on the real
   remote on 2026-11-23. It lives in `app_keys` in `launcher/config.patch`, handled by `HomeKeyService`
   (so build with `HOME_KEY_SERVICE=1`):

   | Button (remote "SONY TV VRC 001") | Scancode | Target |
   |---|---|---|
   | Netflix | 583 (shows as `KEY_ASSISTANT` in getevent) | Apple TV |
   | Prime Video | 490 | Apple TV |
   | Disney+ | 491 | Apple TV |
   | YouTube | 485 (Sony default; not seen in the capture) | Apple TV |

   Target = `input:com.sony.dtv.tvinput.external/.ExternalTvInputService/HDMI200004`, the HDMI-CEC device
   input the TV labels "Apple TV" (HDMI 2, CEC logical address 4); switching to it also wakes the Apple TV.
   That id encodes the port: **if the Apple TV moves to another HDMI port the buttons stop working**. Read the
   new id from `dumpsys tv_input` (`mHdmiInputIdMap`, e.g. `HDMI100004` on HDMI 1) and update the four lines.
   The plain port id for HDMI 2 is `.../HW2`. The PS5 is on HDMI 3 (`HDMI300008`). The raw capture is in
   `lists/remote-getevent-2026-11-23.txt`; the last line there, `KEY_SEARCH`, is the mic button, left alone.

### Gotchas found on this TV

- **Wi-Fi owned by setupwraith.** The saved Wi-Fi network was created during first setup and owned by
  `com.google.android.tungsten.setupwraith`; disabling it would have deleted the network and dropped the TV
  off Wi-Fi/ADB. Fix: forget the network in Settings and re-join it, then check
  `dumpsys wifi | grep -o 'cname=[^ ]*'` says `com.android.tv.settings`. Done before batch 3.
- **setupwraith takes Home** once `launcherx` is off (`RecoveryActivity`). The first
  `build-and-install.sh` run rolled itself back; disabling setupwraith, then re-running with
  `SKIP_BUILD=1`, worked.
- **Display override**: physical 3840x2160 @ 320 dpi, override 1920x1080, as shipped. Not a launcher bug.
- After the first reboot Sony's BRAVIA CAM setup screen flashed for a second (fixed by batch 4).

## Power on to the last input (2026-12-14)

The TV now comes back from standby on the last selected input. It is Sony's own **Power on behavior → Last
input** setting; confirmed working with the stock Home disabled again. No launcher or theme change.

With `com.google.android.apps.tv.launcherx` disabled that menu only shows a spinner (logcat:
`Slice provider is unavailable : content://com.google.android.apps.tv.launcherx.sliceprovider/power_boot_resume`).
To change the setting again, from `upstream/cleanyourtv`:

```bash
tools/venv/bin/python -I tools/tv.py 'pm enable com.google.android.apps.tv.launcherx'   # takes Home meanwhile
# on the TV: gear button > Power on behavior
tools/venv/bin/python -I tools/tv.py 'pm disable-user --user 0 com.google.android.apps.tv.launcherx'
tools/venv/bin/python -I tools/tv.py 'cmd package set-home-activity --user 0 com.gathin.tvhome/.MainActivity'
```

## Sideloaded apps (2026-12-14)

The TV is not signed into Google, so these were sideloaded and **don't update themselves**.

| App | Version | From |
|---|---|---|
| Steam Link (`com.valvesoftware.steamlink`) | latest on 2026-12-14 | Valve, the APK linked on its Steam store page |
| VLC (`org.videolan.vlc`) | 3.7.1 armeabi-v7a | get.videolan.org, checksum matched |
| Kodi (`org.xbmc.kodi`) | 21.3 armeabi-v7a | mirrors.kodi.tv, checksum matched |

`theme/config.json` now also pins those three to the dock (`dock_apps`, `fill_dock: false`; the other apps
stay in the grid below) and sets `gamepad_passthrough: true`, so a game controller reaches Steam Link. While a
controller is connected the streaming-button remap is off. Screenshot: `shots/08-dock-2026-12-14.png`.
Controller behaviour has not been tried yet.

Large uploads: `tv.py --push` and `b64push.py` on a whole APK both timed out on this TV. What worked: `split -b 8M`,
send each piece with `tools/b64push.py`, `cat` them together in `/data/local/tmp`, compare `md5sum`, `pm install`.

## Upstream updates

- **2026-12-14**: submodule moved from `fe6cdce` to `30b33f1`. `launcher/config.patch` applied and was
  regenerated (line offsets only) and `launcher/config.xml` refreshed. The upstream VH21 US list is unchanged.
  Not built, and nothing on the TV changed: it still runs the launcher built from `fe6cdce`.

## Status / to do

- [x] Remote remap: streaming buttons → Apple TV (2026-11-23, see above).
- [x] Checked on the real remote, 2026-11-23: with `HomeKeyService` bound, **held volume moves one step
      per press** (no ramp); the gear button opens quick settings. Both accepted for now.
- [x] Volume ramp back, 2026-11-23: `theme/config.json` sets `volume_pauses_filter: true`, pushed with
      `upstream/cleanyourtv/tools/theme.sh ../../theme` (from the submodule, `TV_HOST=<tv-ip>`).
      Confirmed on the real remote: tap then hold ramps volume; the streaming buttons still go to the Apple TV
      and the gear still works. A volume press pauses the button mapping for 4 s. Undo: `tools/theme.sh --reset`.
      Re-push the theme after reinstalling the launcher if the ramp stops working.
- Note, `getevent` tip: `timeout 180 getevent -lt` through `tv.py` didn't stop on its own here; end it with
      `tools/tv.py 'pkill getevent'` and the output arrives.
- [x] Dock, 2026-12-14: Steam Link, VLC, Kodi (see below).
- [x] **ADB closed**, 2026-12-14: debugging switched off; `tools/adb-closed.py <tv-ip>` reports
      5555 refused. Not re-checked after a restart, and revoking authorisations was not confirmed.
- [x] **ADB closed**, 2026-11-23: Network debugging and USB debugging off, authorisations revoked; after a
      restart from the remote (confirmed both still off) `tools/adb-closed.py <tv-ip>` reports
      5555 refused and no Wireless debugging is advertised. To work on the TV again, turn Network debugging
      back on and accept the prompt, and close it again afterwards the same way.

## Working on it again

```bash
cd apps/cleaned-my-tv
git submodule update --init upstream/cleanyourtv   # fetches the pinned upstream tool (skip if you cloned with --recurse-submodules)
cd upstream/cleanyourtv
python3 -m venv tools/venv && tools/venv/bin/pip install -r tools/requirements.txt
git apply ../../launcher/config.patch      # this TV's launcher config
export TV_HOST=<tv-ip>               # turn Network debugging back on first, accept the prompt
tools/venv/bin/python -I tools/tv.py --probe
```

The build needs JDK 17 (`brew install openjdk@17`) and Android SDK platform 34 + build-tools 34.0.0
(`brew install --cask android-commandlinetools`, then `sdkmanager "platforms;android-34" "build-tools;34.0.0"`).
`launcher/build-and-install.sh` finds both at their Homebrew paths.

| Task | Command (from `upstream/cleanyourtv`) |
|---|---|
| Rebuild + reinstall launcher | `TV_HOST=<tv-ip> HOME_KEY_SERVICE=1 launcher/build-and-install.sh` (keep `HOME_KEY_SERVICE=1` or the remote mapping stops) |
| Re-check after a firmware update | `TV_HOST=<tv-ip> tools/venv/bin/python -I tools/check.py ../../lists/applied.txt` (`--fix` re-disables) |
| Screenshot | `tools/venv/bin/python -I tools/tv.py --screenshot shots/x.png [KEY ...]` |
| Re-enable one app | `tools/venv/bin/python -I tools/tv.py 'pm enable com.netflix.ninja'` |

## Restoring

Everything is reversible. To undo all of it (from `upstream/cleanyourtv`):

```bash
TV_HOST=<tv-ip> tools/restore.sh ../../lists/applied.txt com.google.android.apps.tv.launcherx
```

That re-enables every listed package and the stock Google TV Home. `recovery/` holds the per-run records
`disable.sh` wrote (`~/.cleanyourtv/`), and `backup/packages-disabled.txt` shows what was off at the start
(only the two `b2b` packages). Re-enable setupwraith before any factory reset.

## Upstream (`upstream/cleanyourtv`)

The tool is a git submodule of [jwamin/cleanyourtv](https://github.com/jwamin/cleanyourtv), a fork of
[Gathin23/cleanyourtv](https://github.com/Gathin23/cleanyourtv), pinned to commit `30b33f1`. The monorepo records
that exact commit, so everything keeps working until you choose to move it.

**First use after cloning the monorepo**

```bash
git submodule update --init apps/cleaned-my-tv/upstream/cleanyourtv
```

**Update to the latest upstream**

```bash
gh repo sync jwamin/cleanyourtv                       # bring your fork up to date with Gathin23/cleanyourtv
git submodule update --remote apps/cleaned-my-tv/upstream/cleanyourtv   # fetch it into the submodule
git -C apps/cleaned-my-tv/upstream/cleanyourtv log --oneline -5         # see what changed
# check launcher/config.patch still applies, and the examples/sony-bravia-4k-vh21-us header for new findings
git add apps/cleaned-my-tv/upstream/cleanyourtv
git commit -m "cleaned-my-tv: bump upstream to $(git -C apps/cleaned-my-tv/upstream/cleanyourtv rev-parse --short HEAD)"
```

To go back to the pinned version, run `git submodule update apps/cleaned-my-tv/upstream/cleanyourtv`.
Note that `git pull` on the monorepo does not move a submodule's files by itself: run `git submodule update --init` afterwards.
