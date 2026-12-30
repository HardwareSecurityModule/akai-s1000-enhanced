# Akai S1000 enhanced

This is an updated operating system for the wonderful sounding Akai S1000 sampler. Made by machine, directed by human. The base image is factory OS 4.4. The changes are designed to make it simpler to use and add midi control for more complex realtime expression, with control approaching a full synth. In the release, I've included a small SCSI image containing the OS and a few example programs, so you can easily check out the new features. Mount the image, go into the disk menu and load the new OS, once the OS is loaded, go back to disk and load the entire volume and you will have four programs to use. Key features are:

# Filter and envelopes midi CC 
Realtime filter frequency control including filter envelope depth and key tracking. Also, the amplitude ADSR is now controllable via midi. See table below for CC numbers

# Portamento and mono legato
The Program PTCH menu now includes a glide editor. It includes adjustable time portamento, including autoglide and SH-101 style legato where the envelope doesn't retrigger for the next note. Lovely for doing a Reese bass where you want that sinister note movement 

# Adjust sample volume / normalise in-place
It always annoyed me when I had to retake a sample because the volume wasn't right. I've made that simpler with edit sample->edit 2 then GAIN. Wait a few moments for the GAIN editor to appear. It will attempt to normalise the volume, or you can change it up and down. It overwrites the existing sample when doing this.

# Virtual chopping, auto chopping and JNGL
In Edit Sample->Edit2, to make sampling and chopping breaks easier, you can virtually slice a break across the keyboard from that one in-RAM sample. Press CHOP, then SLCE to enter the edit screen. Hit AUTO and it will chunk your beat into either notes, or passages by selecting THRU. These play from that single sample, mapped to the bottom octave - no need to mess about with keygroups!

If you like, you can also then chop that into real samples using ReNDeR - use the cursor to select a single chop to turn into a single sample, do all of them, or indeed use PROG to render out each sample and make it into a program that you can use right away. If like me you enjoy putting a passage through timestretch, then select that single slice and press the JNGL button - it will turn that slice into a sample, then open up the timestretch editor with some jungle defaults (you can change them as normal), with a renamed target sample, so all you have to do is hit GO - shabba!

# Realtime effects send
Throwing dub-style reverb and delay is now simpler. I wanted to do this using the FX output, but mine is noisy, so it uses Output 8 - on any program, you can now use use MIDI CC to send quick parts of a passage or sequence to external effects via OUT8 to your mixer/effects rack, with variable volume control

# Reliability
I developed this on my own S1000, so its well-tested and my daily driver OS in my home studio. The S1000 has excellent midi timing and it remains here, though using lots of midi tracks and lots of midi CC at once may overwhelm it - I don't tend to use my sampler like that. It has been soak tested in MAME under heavy load and seems to perform well.

As the Akai loads its OS either from internal ROM or from disk, you can always back out this enhancement.

# Development and testing
I've been spending time on this using Astra 6.3, adding small features at a time and back-testing changes, with a focus on musical usability rather than throwing the kitchen sink at it, but will no doubt end up there anyway, such is the law of the universe. If you find any issues, or have feature requests, leave them here on github so I get notified.

I have PiSCSI attached to my S1000, with codex then able to control SCSI from my development workstation, making testing simpler as it can load up a new image for me to test, but it still takes extensive hardware testing to make sure it properly works and doesn't change the original code.

This repo includes firmware patch source and build tools so you can build your own OS images. The 6.68 release also includes a ready-to-boot PiSCSI disk with examples you can play straight away.

Release history
## OS 6.70 · ENV2 MIDI controls and a sample start fix

**[Download the 2 MiB disk (ZIP)](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/releases/download/v6.70/HD5_S1000_OS_6.70_S1K-ENHANCED_2MiB.hds.zip)** · [Release and source](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/releases/tag/v6.70)

Tested on a real S1000. Unzip the disk and boot a copy on PiSCSI without a floppy. The three demo programs from 6.68 are included.

- **ENV2** now responds to CC107–110 for attack, decay, sustain and release. These shape both filter and pitch modulation. Try CC75 below 64 for an inverted filter sweep.
- **CC20 sample start** now works on physical chops in NO LOOPS and ONE SHOT, including chops you’ve already rendered. Send CC20 and play the note again. Virtual slices still follow their markers.

## OS 6.68 · Save your slices, stretch a hit and send it to a delay

**[Download the 2 MiB disk (ZIP)](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/releases/download/v6.68/HD5_S1000_OS_6.68_S1K-ENHANCED_2MiB.hds.zip)** · [Release and source](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/releases/tag/v6.68) · [Full instructions](akai_s1000_reverse_engineering/docs/RELEASE-6.68.md)

Tested on my S1000. Unzip the image, mount a copy on PiSCSI and boot without a floppy. It will load the new OS and you’ll start with **TEST PROGRAM**. To play the demos, load **S1K-ENHANCED → ENTIRE VOLUME → F8 GO** once, then select program **01**.

- **Channel 2 · LEGATO TEST** — Overlap notes for SH101 legato. Set glide time to 000 for instant Reese bass changes. Mode and time now save with the program.
- **Channel 3 · VIRTUAL CHOP** — Play notes **36–46**. The cuts save with the sample. In **EDIT SAMPLE → ED.2 → PARA → SLCE**, audition a slice with ENT/PLAY. Press F4 to render one hit, a whole set or a mapped program. Try **JNGL** to jump straight into time stretch with a hit or phrase.
- **Channel 4 · OUT8 FX SEND** — Connect individual output 8 to a delay and sweep **CC91**. For your own program, leave mono out OFF, keep the stereo level up and set **out8 snd** to 100. The send uses an extra voice when available. No duplicate program needed.

**PARA → GAIN** normalises or changes the volume of a mono sample in place. Make a copy first. This release also fixes a controller memory conflict that could cut notes short.

## MIDI controller table for OS 6.70

These are all **17 performance controls added by S1000 Enhanced**. Send values from **0 to 127** on the program’s MIDI channel. Programs layered on the same channel receive the same controls.

| CC | Control | MIDI values and effect | When change takes effect |
| ---: | --- | --- | --- |
| 5 | Glide time | 0 is shortest, 127 is longest. Use CC65 to enable glide. | Next pitch change |
| 20 | Sample start | 0 starts about 1% into the playable region. 127 starts at the last playable frame. Works on rendered chops in NO LOOPS and ONE SHOT. Virtual slices use their own markers and ignore CC20. | Next note |
| 65 | Glide switch | 0–63 off, 64–127 on. In SH101 mode, switching glide off keeps mono legato with instant pitch changes. | Next pitch change |
| 68 | Glide trigger | With glide enabled, 0–63 glides on every note, 64–127 only on overlapping notes. Select SH101 separately on the panel. | Next note |
| 74 | Filter cutoff | 0 low to 127 high. ENV2 and key follow still work around this cutoff. | Held and new notes |
| 75 | ENV2 → filter amount | 0 = −50, 64 = 0, 127 = +50. Negative values invert the sweep. ENV2 pitch depth stays independent. | Next note |
| 76 | Filter key follow | 0 = −24, 64 = 0, 127 = +24. Positive values make higher notes brighter. | Next note |
| 91 | Individual output 8 send | 0 mutes the send, 127 gives full send. The main stereo level stays unchanged. See the setup below. | Held and new notes |
| 102 | ENV1 attack | 0–127 maps to attack 0–99, shortest to longest. | Next note |
| 103 | ENV1 decay | 0–127 maps to decay 0–99, shortest to longest. | Next note |
| 104 | ENV1 sustain | 0–127 maps to sustain level 0–99, silent to full. | Next note |
| 105 | ENV1 release | 0–127 maps to release 0–99, shortest to longest. Send before note-on. | At key-up on the next note |
| 106 | ENV1 attack key follow | 0 makes higher notes attack faster, 64 disables tracking, 127 makes higher notes attack more slowly. MIDI note 64 stays unchanged. | Next note |
| 107 | ENV2 attack | 0–127 maps to attack 0–99, shortest to longest. | Next note |
| 108 | ENV2 decay | 0–127 maps to decay 0–99, shortest to longest. | Next note |
| 109 | ENV2 sustain | 0–127 maps to sustain level 0–99, minimum to maximum. | Next note |
| 110 | ENV2 release | 0–127 maps to release 0–99, shortest to longest. Send before note-on. | At key-up on the next note |

**Output 8 setup.** In **EDIT PROG → F4 OUT**, set **mono out OFF**, keep **ster.lev** up and set **out8 snd** to **100**. Connect individual output 8 to your effect. The send uses an extra voice when available. For silence between delay throws, send CC91 at 0. Setting the panel send to 000 disables the extra voice for new notes.

**Panel settings and MIDI.** A received CC overrides its setting on that channel without changing the saved program. CC75 and CC76 at 64 actively set zero depth. Leave them unsent to hear the panel values. To clear overrides, save your work, reboot and stop your sequencer from automatically resending them.

**Held notes.** CC120 (All Sound Off) and CC123 (All Notes Off) also clear the glide key history on that channel.

<details>
<summary>Earlier OS 6.4 instructions (6.44 only)</summary>

## OS 6.4 · Virtual slicing and Output 8 send

**[Get the OS 6.4 source](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/releases/tag/v6.4)** · **[Full slicing, send and installation guide](akai_s1000_reverse_engineering/docs/RELEASE-6.4.md)**

Build with `--v64`. The sampler displays **6.44**, the hardware-tested build. Bring your own mono break. All slices share the original sample in RAM.

1. Assign the sample to a program covering MIDI notes **36–51**. Select it in **EDIT SAMPLE → F5 ED.2 → F2 PARA**.
2. Set **type of playback** to **NO LOOPING** for key-up with ENV1 release or **PLAY TO SAMPLE END** for one-shots.
3. Choose **F6 SLCE → F1 AUTO** for up to 16 suggested cuts. Return to SELECT PROG and play from note **36** on your program’s MIDI channel. AUTO keeps your existing program and channel.
4. In SLCE, **CURSOR** selects a start and **DATA** moves it. **F4 STEP** changes precision. **F5 ZERO** snaps a cut to a nearby zero crossing. **F6 ZSTA / F7 ZEND** change the actual sample trim.
5. **F2 MRGE** joins the next slice to the selected one. **F3 THRU** plays from each marker towards the sample end. Toggle back to **CUT** for individual hits. **F8 BACK** returns to PARA.

For equal divisions, press **F5 CHOP** on PARA to cycle through 8, 16, 4, 2 and OFF. **Only one slice map is active.** AUTO and CHOP replace your edits. Maps are temporary and disappear on reboot. Save a copy of the sample before changing its trim.

### Send a hit to an external delay

Connect **individual output 8** to your effect. Try the built-in sine on **program 01, MIDI channel 1** with **CC91**. For your own sound, keep a dry program and layer a copy on the same number and channel. On the copy, open **EDIT PROG → F4 OUT** and set **mono out = 8**, **ster.lev = 0** and **out8 snd = 100**. The extra layer uses another voice per note.

**CC91** changes the send on held and new notes from 0 to 127. Raise it for the last hit, then bring it back to zero. It overrides the panel send on that channel until reboot. [Routing, compatibility and troubleshooting](akai_s1000_reverse_engineering/docs/RELEASE-6.4.md#send-to-a-delay-with-output-8)

</details>

## Earlier OS 6.3 · EFFECT OUT

[OS 6.3 setup and compatibility](akai_s1000_reverse_engineering/docs/RELEASE-6.3.md) applies to the dedicated EFFECT OUT jack on 6.30. Use the Output 8 instructions above for 6.44.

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

### Reese bass with instant legato

On your bass program, open **EDIT PROG → PTCH → F7 GLID**. Press **F5 MODE** to select **SH101** and set **Time** to **000**. This gives you monophonic legato with no pitch slide.

Hold the first key and play the next. The pitch changes instantly while **ENV1** and **ENV2** keep running, so the bass line shares one attack and one filter sweep. You can release the first key while holding the second. For a fresh attack, release all keys before playing the next note.

Tested on a physical Akai S1000 with a Reese bass.

[OS 6.2 release notes, playing tips and installation](akai_s1000_reverse_engineering/docs/RELEASE-6.2.md)

## Akai S1000 Enhanced 6.1

Control sample start, the filter and ENV1 from a sequencer or MIDI controller. **CC75, CC76 and CC106 are new since 4.60.** CC74 now moves the base cutoff while keeping the programmed filter envelope and key follow active, even when you move the knob during a held note.

I was taking my SH-101 for inspiration and checking how snappy the S1000s filters are (very, I measured them at different ADSR positions!) and they are already a lovely expoential slope from factory - now you get classic control of the filter - cutoff, envelope depth, keytracking. Try it with just a square bass from the inbuilt samples to hear how lovely it can sound when you have full midi CC available to you.

I also added key tracking for ENV1 attack, previously only decay and release were able to be modulated.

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
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.68.hds" --v668
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.44.hds" --v64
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
