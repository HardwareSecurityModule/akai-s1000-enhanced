# [OS 6.3 effects send and CC91](RELEASE-6.3.md)

Run the MAME command below with a fresh disposable copy of 6.30 for each script. Replace the script name with test-v63.lua, test-v628.lua, test-v623.lua, test-v622.lua, test-v621.lua and test-v61.lua in turn. Check for PASS and no FAIL in each run. The FX test sends CC91 to two channels, checks the mixer routing bits and sample starts, and exercises the EFCT OUT editor limits. Confirm audible levels separately on the rack.

# [OS 6.1 MIDI controller guide](RELEASE-6.1.md)

To verify 6.1, run the following from the MAME folder with the stock 4.40 BIOS and a disposable copy of the 6.10 disk. Check for `PASS 6.10` in the output. The test injects events into the MIDI receive buffer and checks voice register writes, channel isolation, held-note filter movement and attack tracking.

```powershell
.\mame.exe s1000 -bios v440 -noreadconfig -video none -sound none -nothrottle -seconds_to_run 32 -scsi:5 harddisk -hard2 test.hds -autoboot_delay 1 -autoboot_script ../akai_s1000_reverse_engineering/scripts/test-v61.lua
```

# S1000 4.60 MIDI controller patch

| Control | Behavior |
| --- | --- |
| CC74 | Sets cutoff for held and subsequent notes on the receiving MIDI channel. After the first CC74 on a channel, its value takes precedence over the program cutoff and filter envelope until restart. It uses the stock cutoff lookup table. |
| CC20 | Sets the start of subsequent notes on the receiving channel. Values 0, 64, and 127 map to 1%, about 51%, and the last playable frame. The offset is calculated from the stock note start, including velocity modulation, to the earlier of the sample trim end and the initial playback boundary. Very short regions can quantize several values to the same frame. |
| CC102–105 | Set attack, decay, sustain, and release, in order. Each value from 0–127 maps to the stock 0–99 parameter range. Changes apply to new notes on the receiving channel. Each stage uses its keygroup value until it receives its CC. Note velocity and other stock modulation still apply. |

CC102–105 target ENV1 (amplitude) in both builds.

The CPU EPROM pair and the emulator ROM folder are in `outputs/v440-midi`. The builder takes stock OS 4.40 and writes version 4.60 into the patched OS header. MAME loads the patched ROMs using its `v440` BIOS slot and reports checksum warnings for the modified ROMs. The original archives remain in `mame/roms`.

## Build and verify

Run from the workspace root. The builder requires Node.js, Windows `tar.exe`, and NASM on PATH or supplied as the optional second argument. Use a new output directory.

```powershell
node akai_s1000_reverse_engineering/patches/build-v440-midi.cjs v440-midi-build
node akai_s1000_reverse_engineering/scripts/verify-v440-midi.cjs v440-midi-build/mame-roms
```

To open the packaged image with the MAME front panel:

```powershell
.\mame\mame.exe s1000 -bios v440 -rompath akai_s1000_reverse_engineering/outputs/v440-midi/mame-roms
```

The verification script uses the built-in TEST PROGRAM. The stock test note starts at L6009 address 278, with an initial playback limit at address 447.

| MIDI value on both CCs | Initial sample address | Filter coefficient |
| ---: | ---: | ---: |
| 0 | 279 | `0074h` |
| 64 | 364 | `118Ch` |
| 127 | 447 | `7FFEh` |

The checks compare stock note setup with CC1, verify channel isolation, change cutoff on a held note, and verify that CC20 takes effect on retrigger. The MAME results cover register behavior for the built-in test sample. Physical playback and other sample and loop configurations remain untested.

The patch body occupies ROM padding at `F9000h`. The per-channel controller state uses vacant vector slots `F4h` through `FBh` at RAM addresses `03D0h` through `03EFh`. The emulator tests check for unexpected access to those slots during MIDI playback.
## Stock firmware and trace probe

Run from the workspace root with Node.js and the bundled Windows MAME.

```powershell
node akai_s1000_reverse_engineering/scripts/test-s1000-midi.cjs 0 0 1
node akai_s1000_reverse_engineering/scripts/test-s1000-midi.cjs 127 127 1
```

Arguments are cutoff CC value, sample start CC value, MIDI channel (1–16), and an optional MAME ROM directory. The script uses the v4.40 BIOS and the built-in TEST PROGRAM. It sends CC74, CC20, note-on, and note-off through MAME's MIDI file input and checks all 12 bytes at the V50 serial receive port. It prints the L6009 playback and filter writes as port, data, mask, and CPU PC. Test files and emulator configuration go to a new temporary directory.

## Stock baseline

Channel 1 with values 0/0 and 127/127 produced identical voice-register traces in the bundled MAME. Channel 2 with values 0/64 also passed the serial input check.

| Path | Stock v4.40 evidence |
| --- | --- |
| MIDI receive | The V50 reads port `8020h` at ROM address `E8359h`. MAME reports the next instruction at RAM address `10E0Ah`. The handler enqueues the byte through the pointer at `DS:62C0h`. |
| Controller dispatch | The ROM code at `EDD14h` takes the first data byte in DL, the second in DH, separates status in AH and the zero-based channel in AL, and branches to the CC handler at `EDD86h`. |
| Sample start | The note-start writes at `F431Fh` and `F432Ch` send the two parts of the initial address to the L6009. For the stock test note, MAME reports `4100h = 6000h` and `4020h = 0004h`. |
| Filter | At note start `F4380h` and `F438Eh` write the initial filter coefficient and target. MAME reports `51A0h = 754Ch` and `51C0h = 754Ch` for the stock test note. The trace also shows later target writes during playback. |

ROM addresses above refer to the combined CPU image mapped from `E0000h`, with IC9 at even offsets and IC10 at odd offsets. The observed voice write PCs are in RAM and point past the I/O instruction.
## Disk image build

Use the [disk patch command in the README](../../README.md#patch-an-s1000-hard-disk-image) with your own raw S1000 hard disk image. The patcher expects an S1000 volume in the first volume slot of the first partition and one OS file in that volume. It checks the SHA-256 of the extracted OS file against the supported stock 4.40 disk build. Images containing a different OS build, including other revisions labeled 4.40, are rejected.

The patcher uses the same MIDI assembly as the EPROM builder with the address adjustments needed by the disk loader. It updates the OS file and its directory version field to 4.60 in a new image, preserving the disk layout and contents outside those changes. The command needs Node.js, NASM and the input image. Stock ROMs and MAME are needed only for the separate EPROM workflow.

The earlier 4.50 image was booted in MAME and on a physical S1000 using PiSCSI at ID 5, LUN 0. Both CC74 and CC20 were confirmed on the physical sampler. If replacing a PiSCSI image, detach the old image before attaching the patched copy.

## Held-note reduction prototype

Build the separate OS 4.61 test image from the supported stock 4.40 disk. It uses stock MIDI behavior plus the two prototype controls. Use the regular 4.60 build for the sample-start, cutoff and envelope controls.

```text
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "crush-4.61.hds" --crush-prototype
```

On the sampler, duplicate the built-in SINE into a disposable sample named `CRUSH`. Assign the copy to a keygroup and keep its loop enabled. Hold a note and send CC106 or CC107 on the same MIDI channel. The firmware will only write a playing mono sample named `CRUSH` with exactly 256 frames.

| Control | Effect |
| --- | --- |
| CC106 | Eight bit-depth settings from 16 to 2 bits |
| CC107 | Eight sample-and-hold settings from 1 to 128 source frames |

The first accepted CC replaces the test copy’s waveform in RAM with a generated triangle. Each update regenerates the triangle using both current settings, so changing one control preserves the other’s setting. Zero on both controls gives the clean triangle. Recreate the copy to get its original waveform back.

MAME verification covers disk boot, writes on a held note, and the sample-name and MIDI channel guards. Verify audible behavior and MIDI timing on the physical S1000.

## Note-on bit depth for longer samples

OS 4.65 uses BIT in Sample Edit ED.2 to create copies with lower bit depth and a sample-and-hold effect. CC106 selects a copy at note-on. Each voice keeps its selected copy for its lifetime. This separate test build uses stock MIDI behavior plus the note-on selector.

```text
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "depth-4.65.hds" --crush-note-on
```

1. Upload or load one **mono** loop named `RIFF-16`. Use a stem of one to nine characters so the name fits the S1000’s 12-character field.
2. Select that sample under **EDIT SAMPLE → ED.2 → PARA** and press **BIT (F5)**. This runs the stock COPY operation for `RIFF-10`, `RIFF-8` and `RIFF-6` and processes only the destination audio. Allow enough free RAM for three copies. If the operation stops because of insufficient RAM or an existing name, it may have already created some copies. To regenerate 4.64 copies with the new effect, remove the old variants or use a fresh stem.
3. In Program Edit, assign `RIFF-16` to the keygroup as usual. Send CC106 on the note’s MIDI channel before triggering it.

| CC106 value | Depth | Frames per hold |
| --- | --- | --- |
| 0–31 | Clean 16-bit | 1 |
| 32–63 | 10-bit | 2 |
| 64–95 | 8-bit | 4 |
| 96–127 | 6-bit | 8 |

If a requested mono copy is missing or its length or trim differs, the voice plays the clean sample. All copies still use 16-bit sample RAM. Four copies of a 10-second mono sample at 44.1 kHz need about 3.36 MiB total.

MAME verified the ED.2 BIT action, quantized PCM with frame holds across copy-buffer boundaries, and selection at every CC106 boundary while earlier notes were held. The test substitutes waveform-port readback because MAME 0.289 returns the address on that read. OS 4.65 BIT also worked on the physical S1000 booted from PiSCSI.
