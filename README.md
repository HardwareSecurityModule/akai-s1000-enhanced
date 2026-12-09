# Akai S1000 enhanced

Firmware patch source and build tools for the Akai S1000. Supply your own stock OS 4.40 image to build a patched copy.

**Tested on a real Akai S1000 with PiSCSI.** OS 4.65’s BIT workflow with sample-rate reduction and OS 4.60’s amplitude envelope controls worked on the hardware. The earlier 4.50 disk build also passed the cutoff and sample-start tests.

## MIDI controls

The builds below are separate. Each control applies to its receiving MIDI channel.

| Build | MIDI CC | Effect |
| --- | --- | --- |
| 4.60 | CC20 | Sample start for new notes. Values 0–127 span about 1% to the last playable frame, bounded by trim and the initial playback limit. |
| 4.60 | CC74 | Filter cutoff for held and new notes. |
| 4.60 | CC102 | ENV1 amplitude attack for new notes. |
| 4.60 | CC103 | ENV1 amplitude decay for new notes. |
| 4.60 | CC104 | ENV1 amplitude sustain for new notes. |
| 4.60 | CC105 | ENV1 amplitude release for new notes. |
| 4.65 BIT | CC106 | Bit depth and sample-rate reduction for new notes. Held notes keep the copy they started with. |
| 4.61 short-loop prototype | CC106, CC107 | Bit depth and sample-and-hold on a held 256-frame test sample. [Prototype setup](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md#held-note-reduction-prototype) |

### OS 4.65 BIT

Load one mono sample named `SAMPLE1-16`. Select it under **EDIT SAMPLE → ED.2 → PARA**, then press **BIT (F5)**. The sampler creates `SAMPLE1-10`, `SAMPLE1-8`, and `SAMPLE1-6` in RAM. Assign the clean `SAMPLE1-16` to the keygroup as usual. CC106 chooses a matching copy by name when a note starts.

| CC106 value | Bit depth | Frames per hold |
| --- | --- | --- |
| 0–31 | Clean 16-bit | 1 |
| 32–63 | 10-bit | 2 |
| 64–95 | 8-bit | 4 |
| 96–127 | 6-bit | 8 |

Allow space for three additional copies in sample RAM. [BIT setup and verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md#note-on-bit-depth-for-longer-samples)

## Build a PiSCSI disk image

With Node.js and NASM installed, run one of these commands from the repository root. Use your own raw Akai `.hds` image with the supported stock OS 4.40 disk file in its first volume.

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "patched-4.65.hds" --crush-note-on
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "patched-4.60.hds"
```

If NASM is outside your PATH, pass its executable path as the third argument, before any build option. The script checks the stock OS file and writes to a new filename. Mount the output on PiSCSI, then power on the S1000 with no floppy inserted. Automatic loading requires a disk OS newer than the sampler’s ROM. Save any samples and programs in RAM before loading a new OS. [Disk image requirements](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md#disk-image-build)

### Build EPROM images

The patch passed register-level tests in MAME with the built-in test program. Physical playback with these patched EPROMs remains untested. [Build and MAME verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md)

From the repository root, supply your own stock v4.40 ROM set at `mame/roms/s1000.zip`. The builder also uses `mame/roms/hd61830.zip` for the MAME test directory. Building requires Node.js, NASM, and Windows `tar.exe`. The verification scripts use `mame/mame.exe`.

```powershell
node akai_s1000_reverse_engineering/patches/build-v440-midi.cjs v440-midi-build
node akai_s1000_reverse_engineering/scripts/verify-v440-midi.cjs v440-midi-build/mame-roms
```

## SCSI bridge

The physical setup passed tests for listing resident samples, downloading and uploading PCM, reading program headers and keygroups, and creating a new program. The PiSCSI service was restored after each test. [Hardware setup, protocol, and test results](akai_s1000_reverse_engineering/docs/SCSI_BRIDGE.md)

This repository ships patch source, tools, and documentation. Stock firmware, generated ROMs and disk images, manuals, emulator binaries, and sampler exports are kept locally. The earlier [reverse-engineering notes](akai_s1000_reverse_engineering/README.md) contain provisional hypotheses. See the [build and verification guide](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md) for the tested firmware paths.
