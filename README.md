# Akai S1000 enhanced

This project builds Akai S1000 OS 4.50 with MIDI controller updates from stock OS 4.40 and includes notes from testing SCSI transfers through a PiSCSI-equipped Raspberry Pi Zero 2 W.

## Firmware patch

- **CC74** sets cutoff for held and new notes on the receiving MIDI channel.
- **CC20** sets the start of the next note on that channel. Values 0–127 map from 1% to the last playable frame, bounded by the selected sample's trim end and initial playback boundary.

The patch passed register-level tests in MAME with the built-in test program. Physical playback with these patched EPROMs remains untested. [Build and MAME verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md)

From the repository root, supply your own stock v4.40 ROM set at `mame/roms/s1000.zip`. The builder also uses `mame/roms/hd61830.zip` for the MAME test directory. Building requires Node.js, NASM, and Windows `tar.exe`. The verification scripts use `mame/mame.exe`.

```powershell
node akai_s1000_reverse_engineering/patches/build-v440-midi.cjs v440-midi-build
node akai_s1000_reverse_engineering/scripts/verify-v440-midi.cjs v440-midi-build/mame-roms
```

## SCSI bridge

The physical setup passed tests for listing resident samples, downloading and uploading PCM, reading program headers and keygroups, and creating a new program. The PiSCSI service was restored after each test. [Hardware setup, protocol, and test results](akai_s1000_reverse_engineering/docs/SCSI_BRIDGE.md)

Stock and patched ROM images, manuals, emulator binaries, sampler exports, and machine-specific configuration are local inputs or outputs. The earlier [reverse-engineering notes](akai_s1000_reverse_engineering/README.md) contain provisional hypotheses from before the platform and firmware paths were identified. The MIDI patch build and verification notes describe the tested implementation.
