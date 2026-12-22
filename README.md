<p align="center">
  <img src="docs/screenshots/popover.png" width="460" alt="OnlyEQ menu bar popover">
</p>

# OnlyEQ

System-wide parametric EQ for macOS. Lives in the menu bar. No virtual audio drivers.

Every Mac EQ I tried either made me install BlackHole or a HAL driver, charged for parametric bands, or buried a simple job under a complicated UI. OnlyEQ instead uses the process tap API Apple added in macOS 14.4: it taps the system output mix, runs it through biquad filters, and plays the result back to your output device. Nothing to install, no password, no coreaudiod restarts, and your volume keys keep working. Adds about 10 ms of latency at the default 256-frame buffer (configurable from 128 to 1024 in Settings — this is fine for music and video; for latency-critical monitoring in a DAW, add the DAW to the exclude list instead).

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/zollans/OnlyEQ/main/scripts/install.sh | bash
```

The app isn't notarized (there's no paid developer account behind this), so the script clears the quarantine flag after downloading — [read it first](scripts/install.sh) if that concerns you.

With [Homebrew](https://brew.sh):

```sh
brew tap zollans/tap
brew trust --cask zollans/tap/onlyeq
brew install --cask onlyeq
```

Homebrew asks you to trust casks from taps outside its official ones; `brew trust` covers only the OnlyEQ cask. Homebrew keeps the quarantine flag, so on first launch open System Settings → Privacy & Security and click **Open Anyway**.

Or build from source, it takes about a minute and only needs the Xcode Command Line Tools:

```sh
git clone https://github.com/zollans/OnlyEQ && cd OnlyEQ
./scripts/build-app.sh && cp -R build/OnlyEQ.app /Applications/
```

Requires macOS 14.4 or newer. On first launch it asks for System Audio Recording permission — that's the tap. macOS shows the purple recording indicator while EQ is active; audio never leaves your machine.

OnlyEQ checks for signed updates automatically and installs them in the background. The original Mac that held the Sparkle private key became unavailable before the key was backed up. Versions through 1.2.3 trust that old key, and OnlyEQ is ad-hoc signed rather than Developer ID signed, so Sparkle cannot securely rotate to a replacement key through an automatic update.

Version 1.2.4 therefore starts a new signing chain with a backed-up key and a separate `appcast-v2.xml` feed. Keeping the feeds separate prevents older clients from being offered an archive they cannot verify. Versions through 1.2.3 need one manual installation of 1.2.4; automatic updates resume normally afterward. Right-click the menu-bar icon and choose **Check for Updates…** to check immediately.

## What it does

<p align="center">
  <img src="docs/screenshots/editor.png" width="760" alt="OnlyEQ parametric editor">
  <img src="docs/screenshots/editor-channels.png" width="760" alt="OnlyEQ editor with separate left and right bands">
</p>

- Parametric EQ with a draggable curve editor. Peak, shelves, high/low pass, notch, band pass — as many bands as you want.
- Separate left and right EQ when you need it: switch any band to L or R only, and the curve splits to show each channel. Reads and writes Equalizer APO `Channel:` blocks, so per-channel REW and AutoEq exports load as-is.
- Exports the current preset as Equalizer APO / AutoEq text, a GraphicEQ curve for Wavelet, or OnlyEQ JSON.
- Sorts your presets by name, last modified, or date added.
- Imports every headphone EQ format I could find: AutoEq, Equalizer APO, peqdb, Wavelet/GraphicEQ, Poweramp, OPRA, Peace, REW, eqMac. Drop a file, paste text, or search the peqdb and AutoEq databases from inside the app.
- Per-device profiles. Your headphone preset kicks in when the headphones connect; your speakers keep theirs.
- Volume boost up to 200%, automatic preamp so boosted EQ doesn't clip, a limiter as a safety net, A/B compare, one-click bypass.
- An exclude list for apps that handle their own audio (DAWs, Zoom).
- Global hotkeys for toggling EQ and cycling output devices. Launch at login. That's it — one popover, one editor window, one settings window.
- Signed automatic updates powered by [Sparkle](https://sparkle-project.org/).

<p align="center">
  <img src="docs/screenshots/import.png" width="620" alt="OnlyEQ import sheet">
</p>

## How it works

A muted global process tap silences the original system output; the tap and the real output device get wrapped in a private aggregate device; an IO callback reads the tapped audio, runs it through RBJ cookbook biquads (plus preamp and a stereo-linked limiter), and writes it to the device. Filter changes swap in atomically without touching the audio thread.

This is the same approach the newer generation of Mac audio tools moved to after macOS 14.4, and it kills the classic virtual-driver failure modes: Bluetooth devices distorting until reconnect, sample-rate mismatches, apps escaping the EQ because they pin their output device, and the driver breaking on every macOS update.

While EQ runs, Core Audio keeps the output device awake, and that stops the Mac from idle-sleeping. **Pause EQ when nothing is playing** in Settings → Advanced (off by default) tears the tap and aggregate down after 20 seconds without playback and brings them back when an app starts playing. The first moment of that playback skips the EQ and its preamp, so it can sound louder. EQ stays on when OnlyEQ is what sets the level: on outputs with no volume control of their own, and above 100% volume.

Trade-offs, honestly: the purple recording dot is always on while EQ runs, macOS below 14.4 isn't supported, and pro-audio apps doing their own low-level routing can misbehave with taps — that's what the exclude list is for.

## Development

Plain SwiftPM with no Xcode project. Sparkle is the sole package dependency:

```sh
swift run OnlyEQ --test               # self-test suite (importer + DSP)
swift run OnlyEQ --engine-probe       # headless engine check, prints JSON
swift run OnlyEQ --editor-probe       # 15-second editor UI profiling run
swift run OnlyEQ --profile-suggestion-probe # previews Bluetooth profile discovery
swift run OnlyEQ --menu-panel-probe    # previews the arrowless menu panel
swift run OnlyEQ --screenshots out/   # renders the README screenshots
./scripts/build-app.sh release        # universal binary release build
./scripts/prepare-release.sh 1.2.5    # signed archive + v2 appcast
```

Tests run inside the binary because the Command Line Tools don't ship XCTest. Diagnostics land in `~/Library/Logs/OnlyEQ.log`.

## Credits

OnlyEQ stands on a lot of other people's work, and it's only fair to say what came from where:

- [SoundMax](https://github.com/snap-sites/SoundMax) (and the [SoundMaxx](https://github.com/brimell/SoundMaxx) fork) was the direct inspiration — a native menu bar EQ for the Mac. OnlyEQ started as "that, but without the BlackHole dependency."
- The feature set borrows liberally from the apps that got these things right first: [eqMac](https://eqmac.app) (in-app AutoEq browsing), [SoundSource](https://rogueamoeba.com/soundsource/) (quick device switching, per-device behavior), and [FineTune](https://github.com/ronitsingh10/FineTune) (the per-app exclude list as the escape hatch for DAWs).
- Headphone correction data comes from [AutoEq](https://github.com/jaakkopasanen/AutoEq) by Jaakko Pasanen and from [peqdb.com](https://peqdb.com) — the in-app browser fetches straight from both. The presets themselves build on measurements by oratory1990 and the many reviewers whose data those databases aggregate. None of that data is mine; it belongs to those projects and people.
- The filter math is Robert Bristow-Johnson's [Audio EQ Cookbook](https://www.w3.org/TR/audio-eq-cookbook/), used by basically every parametric EQ in existence.
- The capture approach uses Apple's Core Audio process tap API; [AudioCap](https://github.com/insidegui/AudioCap) by Guilherme Rambo was the best public documentation of how it fits together.
- Import formats were reverse-engineered from public exports and docs of [Equalizer APO](https://sourceforge.net/projects/equalizerapo/), [Wavelet](https://pittvandewitt.github.io/Wavelet/), Poweramp, [Peace](https://sourceforge.net/projects/peace-equalizer-apo-extension/), [REW](https://www.roomeqwizard.com), the [OPRA project](https://github.com/opra-project/OPRA), and eqMac.

## License

Public domain, under [The Unlicense](LICENSE). Do whatever you want with it — no attribution required.
