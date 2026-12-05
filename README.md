# Akai S1000 enhanced

This project builds Akai S1000 OS 4.50 with MIDI controller updates from stock OS 4.40 and includes notes from testing SCSI transfers through a PiSCSI-equipped Raspberry Pi Zero 2 W.

**Tested on a real Akai S1000.** The sampler booted OS 4.50 from a patched PiSCSI disk image, and both CC74 cutoff and CC20 sample start worked on the hardware.

## Firmware patch

- **CC74** sets cutoff for held and new notes on the receiving MIDI channel.
- **CC20** sets the start of the next note on that channel. Values 0–127 map from 1% to the last playable frame, bounded by the selected sample's trim end and initial playback boundary.

### Patch an S1000 hard disk image

With Node.js and NASM installed, run this from the repository root using your own raw Akai `.hds` image. Its first volume must contain the supported stock S1000 OS 4.40 disk file.

```text
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "patched-4.50.hds"
```

If NASM is outside your PATH, pass the path to its executable as the third argument. The script checks the stock OS file and writes a new image. Use an output filename that does not already exist. Mount the output on your SCSI disk emulator, then power on the S1000 with no floppy inserted. OS 4.50 must be newer than the version already in the sampler's ROM for automatic loading. [Disk image requirements and verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md#disk-image-build)

### Build EPROM images

The patch passed register-level tests in MAME with the built-in test program. Physical playback with these patched EPROMs remains untested. [Build and MAME verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md)

From the repository root, supply your own stock v4.40 ROM set at `mame/roms/s1000.zip`. The builder also uses `mame/roms/hd61830.zip` for the MAME test directory. Building requires Node.js, NASM, and Windows `tar.exe`. The verification scripts use `mame/mame.exe`.

```powershell
node akai_s1000_reverse_engineering/patches/build-v440-midi.cjs v440-midi-build
node akai_s1000_reverse_engineering/scripts/verify-v440-midi.cjs v440-midi-build/mame-roms
```

## SCSI bridge

The physical setup passed tests for listing resident samples, downloading and uploading PCM, reading program headers and keygroups, and creating a new program. The PiSCSI service was restored after each test. [Hardware setup, protocol, and test results](akai_s1000_reverse_engineering/docs/SCSI_BRIDGE.md)

Stock and patched ROM images, manuals, emulator binaries, sampler exports, and machine-specific configuration are local inputs or outputs. The earlier [reverse-engineering notes](akai_s1000_reverse_engineering/README.md) contain provisional hypotheses from before the platform and firmware paths were identified. The MIDI patch build and verification notes describe the tested implementation.
