MacEqualizer is a lightweight menu bar equalizer for macOS 14.2 or later.

- Press Enter in **Save as** to save the named preset. Reusing a name overwrites it.
- Update the selected preset with one click using **Save**. A dot marks unsaved edits.
- Save named presets and reuse them on any output device from the menu bar or main window
- Restore the correct band count and preamp automatically, overwrite or delete saved presets
- Persistent menu bar button with clearer active and bypass indicators
- Five bands at ±12 dB or ten bands at ±24 dB with Advanced enabled
- Independent basic and advanced settings for each audio output
- Flat, Bass, Vocals and Treble presets, adjustable preamp, English and Turkish UI

### Install
Download MacEqualizer-arm64.zip for Apple silicon, extract it and move MacEqualizer.app to Applications. Audio processing starts automatically at launch. Use the switch to bypass it. Grant system audio access when prompted. Start at low volume and lower the preamp before applying large boosts.

### Preview limitations
The app is ad hoc signed and has not been notarized by Apple. macOS may block the downloaded app or ask for audio permission again after updates. To build locally, use `make run` with Xcode or Command Line Tools. Only the default stereo output is processed. Live audio routing has not been verified across devices.

Filter response and profile tests passed. Use `shasum -a 256 -c SHA256SUMS.txt` in the download directory to check the archive.
