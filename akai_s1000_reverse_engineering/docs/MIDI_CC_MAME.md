# S1000 4.50 MIDI controller patch

| Control | Behavior |
| --- | --- |
| CC74 | Sets cutoff for held and subsequent notes on the receiving MIDI channel. After the first CC74 on a channel, its value takes precedence over the program cutoff and filter envelope until restart. It uses the stock cutoff lookup table. |
| CC20 | Sets the start of subsequent notes on the receiving channel. Values 0, 64, and 127 map to 1%, about 51%, and the last playable frame. The offset is calculated from the stock note start, including velocity modulation, to the earlier of the sample trim end and the initial playback boundary. Very short regions can quantize several values to the same frame. |

The CPU EPROM pair and the emulator ROM folder are in `outputs/v440-midi`. The builder takes stock OS 4.40 and writes version 4.50 into the patched OS header. MAME loads the patched ROMs using its `v440` BIOS slot and reports checksum warnings for the modified ROMs. The original archives remain in `mame/roms`.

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

The patcher uses the same MIDI assembly as the EPROM builder with the address adjustments needed by the disk loader. It updates the OS file and its directory version field to 4.50 in a new image, preserving the disk layout and contents outside those changes. The command needs Node.js, NASM and the input image. Stock ROMs and MAME are needed only for the separate EPROM workflow.

The 4.50 image was booted in MAME and on a physical S1000 using PiSCSI at ID 5, LUN 0. Both CC74 and CC20 were confirmed on the physical sampler. If replacing a PiSCSI image, detach the old image before attaching the patched copy.
