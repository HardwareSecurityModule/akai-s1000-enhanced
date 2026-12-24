# Akai S1000 enhanced

This is an updated operating system for the wonderful sounding Akai S1000 sampler. In the main, the changes are designed to add midi control for more complex expression and realtime filter control over depth and keytracking as you would expect on a full subtractive synth. I've also added portamento, including autoglide and SH-101 style legato where the envelope doesn't retrigger for the next note. The original FX output was a simple on/off switch, so i've updated that to be fully adjustable via midi CC so you can send quick parts of a passage to external effects, dub style! There is a new program "SQUARE TEST" on midi channel 2, with mono legato enabled so you can easily hear it for yourself. I think it sounds very good! 

I developed this on my own S1000, so its well-tested. I am adding small features at a time, with a focus on musical usability rather than throwing the kitchen sink at it, but will no doubt end up there anyway, such is the law of the universe

Made by machine, directed by human

If you find any issues, or have feature requests, leave them here on github so I get notified

This repo includes firmware patch source and build tools for the Akai S1000. Supply your own stock OS 4.40 image to build a patched copy as I won't host Akai OS images here.

## OS 6.3 · Variable effects send and CC91

Open **EDIT PROG → F4 OUT → EFCT OUT** to set each program’s send from **000 to 100**. Connect EFFECT OUT to an external delay or reverb. For a delay throw, raise **CC91** on the last note of a phrase and bring it back to zero. The dry stereo level stays the same.

CC91 controls held and new notes on its MIDI channel, including programs sharing that channel. It overrides the panel until reboot. The mixer offers eight settings including off. Save intermediate settings in separate program copies if you also use older firmware.

Both sounds are ready on **program 01**. Play the sine on channel 1 and the SH101 square bass on channel 2. Build with **`--v63`** for OS **6.30**.

[6.3 setup, CC91 values and compatibility](akai_s1000_reverse_engineering/docs/RELEASE-6.3.md) · [MIDI send test](akai_s1000_reverse_engineering/docs/S1000-CC91.mid)

## OS 6.28 · Play both sounds on program 1

Leave the S1000 on **program 01** after booting. Set two sequencer tracks to the same MIDI output and choose a different channel for each. No Program Change message is needed.

| MIDI channel | Program 01 sound | Playing mode |
| --- | --- | --- |
| 1 | TEST PROGRAM · sine | Polyphonic |
| 2 | SQUARE TEST · square bass | SH101 legato, glide time 010 |

Hold a chord on channel 1 and overlap bass notes on channel 2. The bass slides without restarting its envelopes. Leave a gap for a fresh attack. Both sounds can play together. This routing has been tested on a physical Akai S1000.

Build from this branch with your own supported stock 4.40 disk, Node.js and NASM.

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.28.hds" --v628
```

The original **v6.2** release below still uses program 02 for SQUARE TEST. Use `--v62` to build that version.

## Akai S1000 Enhanced OS 6.2

Play a bass line with short gaps, then overlap just the notes you want to slide. **AUTO** gives each new note its own attack. **SH101** lets a whole phrase share one attack and one filter sweep. All nine MIDI controls from 6.1 are still available.

Select **02 SQUARE TEST** for a ready-to-play square bass with SH101 legato. Open **EDIT PROG → PTCH → F7 GLID** and try F5 MODE to compare OFF, ON, AUTO and SH101. CC5 controls glide time, CC65 switches glide on and off, and CC68 selects every-note or overlap-only glide.

[OS 6.2 release notes, playing tips and installation](akai_s1000_reverse_engineering/docs/RELEASE-6.2.md)

## Akai S1000 Enhanced 6.1

Control sample start, the filter and ENV1 from a sequencer or MIDI controller. **CC75, CC76 and CC106 are new since 4.60.** CC74 now moves the base cutoff while keeping the programmed filter envelope and key follow active, even when you move the knob during a held note.

I was taking my SH-101 for inspiration and checking how snappy the S1000s filters are (very, I measured them at different ADSR positions!) and they are already a lovely expoential slope from factory - now you get classic control of the filter - cutoff, envelope depth, keytracking. Try it with just a square bass from the inbuilt samples to hear how lovely it can sound when you have full midi CC available to you.

I also added key tracking for ENV1 attack, previously only decay and release were able to be modulated.

### MIDI controller map

All nine controls receive values from 0 to 127 independently on each MIDI channel. CC74 affects held and new notes. The other eight take effect when you play the next note.

| CC | Control | Effect on S1000 program |
| --- | --- | --- |
| 20 | Sample start | Move from about 1% into the playable region to its last playable frame. Trim, playback boundaries and velocity still affect the start. Even 0 skips a little of the transient. |
| 74 | Filter cutoff | Sweep from low to high. ENV2 and key follow work around this base, within the filter limits. |
| 75 | ENV2 → filter amount | 0 gives −50, 64 gives zero and 127 gives +50. Negative values invert the sweep. ENV2 pitch amount stays independent. |
| 76 | Filter key follow | 0 gives −24, 64 gives zero and 127 gives +24. Positive values make higher notes brighter. |
| 102 | ENV1 attack | Set the base rise time from 0 to 99. |
| 103 | ENV1 decay | Set the time control for the fall toward sustain from 0 to 99. |
| 104 | ENV1 sustain | Set the held level from 0 to 99. |
| 105 | ENV1 release | Set the release time control from 0 to 99. Send it before note-on, even though you hear it at key-off. |
| 106 | ENV1 attack key follow | 0 makes higher notes attack faster, 64 disables tracking and 127 makes higher notes attack more slowly. |

### What happens to the front panel?

- **Start with the program.** Until a CC arrives, the sampler uses the corresponding program or keygroup value. Send only CC74 and you can still edit ENV2 amount and key follow on the FILTER page. CC75 and CC76 each take over only their own setting.
- **Overrides stay on the channel.** They leave the displayed and saved program values intact. Changing programs on that channel can carry the overrides into the next sound. Save your automation in the sequencer. To restore panel control, save your work, reboot and prevent your sequencer from resending those CCs.
- **Centre means zero modulation.** CC75 or CC76 at 64 overrides a nonzero panel value with zero. To keep the panel setting, leave that CC unsent. Watch for automatic knob snapshots when a project opens.
- **Attack tracking adds to the existing attack.** MIDI note 64 stays unchanged. At full tracking the attack changes by 12 parameter steps per octave, limited to 0–99. It builds on the panel attack or CC102 and the original velocity response. The original key-to-decay/release setting still works independently.

**Try it.** Set ENV1 attack to 50, turn off velocity-to-attack modulation and play MIDI notes 52, 64 and 76 at the same velocity. With CC106 at 127, expect attack settings of 38, 50 and 62 before any other offsets. Send 0 to reverse the pattern or 64 for equal attacks.

[6.1 installation, compatibility and test notes](akai_s1000_reverse_engineering/docs/RELEASE-6.1.md). The stock diagnostic monitor is unavailable in 6.1. CC106 in the separate BIT build controls bit depth.

## Earlier and separate builds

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
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.30.hds" --v63
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.20.hds" --v62
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.10.hds" --v61
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "patched-4.65.hds" --crush-note-on
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "patched-4.60.hds"
```

If NASM is outside your PATH, pass its executable path as the third argument, before any build option. The script checks the stock OS file and writes to a new filename. Mount the output on PiSCSI, then power on the S1000 with no floppy inserted. Automatic loading requires a disk OS newer than the sampler’s ROM. Save any samples and programs in RAM before loading a new OS. [Disk image requirements](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md#disk-image-build)

### Build 4.60 EPROM images

The patch passed register-level tests in MAME with the built-in test program. Physical playback with these patched EPROMs remains untested. [Build and MAME verification](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md)

From the repository root, supply your own stock v4.40 ROM set at `mame/roms/s1000.zip`. The builder also uses `mame/roms/hd61830.zip` for the MAME test directory. Building requires Node.js, NASM, and Windows `tar.exe`. The verification scripts use `mame/mame.exe`.

```powershell
node akai_s1000_reverse_engineering/patches/build-v440-midi.cjs v440-midi-build
node akai_s1000_reverse_engineering/scripts/verify-v440-midi.cjs v440-midi-build/mame-roms
```

## SCSI bridge

The physical setup passed tests for listing resident samples, downloading and uploading PCM, reading program headers and keygroups, and creating a new program. The PiSCSI service was restored after each test. [Hardware setup, protocol, and test results](akai_s1000_reverse_engineering/docs/SCSI_BRIDGE.md)

This repository ships patch source, tools, and documentation. Stock firmware, generated ROMs and disk images, manuals, emulator binaries, and sampler exports are kept locally. The earlier [reverse-engineering notes](akai_s1000_reverse_engineering/README.md) contain provisional hypotheses. See the [build and verification guide](akai_s1000_reverse_engineering/docs/MIDI_CC_MAME.md) for the tested firmware paths.
