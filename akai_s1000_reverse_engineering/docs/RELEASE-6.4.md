# Akai S1000 Enhanced OS 6.4

**The sampler displays 6.44.** This is the build tested on a physical S1000. Play a break across the keyboard from a single mono sample, join adjacent hits into phrases, or let each key play through to the end. Send individual notes to a delay on **individual output 8** with CC91.

## Build and boot

Download the [v6.4 source](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/archive/refs/tags/v6.4.zip), extract it and open a terminal in the project folder. Install Node.js and NASM. Supply your own supported stock OS 4.40 hard disk image with the OS in the first volume. Keep the original and use a fresh output filename.

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.44.hds" --v64
```

If NASM is outside your PATH, insert its executable path before `--v64`. The equivalent `--v644` option builds the same firmware. Save your RAM work, attach the new image to PiSCSI and power on without a floppy. Automatic boot requires a disk OS newer than the installed ROM. Check for **6.44**. As in 6.3, the stock diagnostic monitor is unavailable. BIT remains a separate build.

## Play your first break

1. Load or record a **mono** drum loop. Assign it to a program keygroup that covers MIDI notes **36–51**. Use one zone, normal tuning and no other layers on that channel for the first test.
2. Select the loop in **EDIT SAMPLE → F5 ED.2 → F2 PARA**. On the **type of playback** line, use the DATA wheel to choose **NO LOOPING** for gated playing or **PLAY TO SAMPLE END** for one-shots.
3. Press **F6 SLCE → F1 AUTO**. The sampler looks for attacks in the trimmed audio and suggests up to 16 slices. For example, **02/11 NOTE 37** means the second of 11 slices is selected, with the full map on notes **36–46**. Frame is the selected start position. Start and End show the overall sample trim.
4. Return to **SELECT PROG**. Play the program on its own MIDI channel. Start at **MIDI note 36** and work upwards. Octave names vary between controllers. The editor's NOTE display identifies the selected marker.

AUTO creates a temporary map on the source sample. It does not create a program, assign a MIDI channel or copy any audio. Channel 3 was used for development only. Other programs using the same source can also play the cuts. In-range slices play at the sample's original pitch and bypass velocity start offsets and CC20. Outside the mapped range the sample plays normally if the keygroup covers that note. If you hear the complete loop changing pitch, check the **numeric note**, source, program and key range.

## Edit the map

Open **EDIT SAMPLE → F5 ED.2 → F2 PARA → F6 SLCE** with the same sample selected.

| Control | What it does |
| --- | --- |
| F1 AUTO | Replaces the current map and returns to CUT. Running it again discards manual adjustments and merges. |
| CURSOR wheel | Selects the slice whose start you want to edit. |
| DATA wheel | Moves that start and the preceding slice's end together. The first start follows the sample trim. To lengthen a slice, select the following slice and move its start later. |
| F2 MRGE | Joins the selected slice to the next by removing their shared cut. Later slices move down one MIDI note. Repeat for longer passages. LAST means there is no following slice. |
| F3 THRU | Toggles CUT and THRU. CUT stops at the next marker. THRU keeps every start but plays towards the trimmed sample end. Toggle back to restore the same cuts. |
| F4 STEP | Cycles through 1, 8, 64 and 512 frames per DATA step. Use a large step to move quickly, then 1 for fine edits. |
| F5 ZERO | Snaps the selected internal cut to a nearby zero or sign change. Audition it afterwards, as a click can remain. |
| F6 ZSTA / F7 ZEND | Snap the **actual sample trim** start or end, even without AUTO. Saving the sample keeps those trim edits. Work on a copy if you want to preserve the original trim. |
| F8 BACK | Returns to PARA, where you can change the playback setting. |

**Try a phrase.** Select slice 01 and press MRGE twice. Note 36 now plays the first three hits together in CUT. Press THRU to let every note run forwards from its marker. With **NO LOOPING**, releasing a key starts ENV1 release. Set a short release for tight gates. With **PLAY TO SAMPLE END**, key-up lets the voice continue to the CUT or THRU endpoint. Use these two settings for slicing. The loop modes also behave as one-shots on mapped slices.

### Equal divisions and switching off

On **PARA**, press **F5 CHOP** to cycle through equal divisions. This replaces an AUTO map, so finish any manual work first. Watch the displayed count and range.

| CHOP | MIDI notes |
| --- | --- |
| 08 | 36–43 |
| 16 | 36–51 |
| 04 | 36–39 |
| 02 | 36–37 |
| OFF | Ordinary keyboard playback |

Short samples may skip larger counts. For editable markers, MRGE and THRU, use **SLCE → AUTO**. The playback setting on PARA applies to both equal and automatic chops.

### Limits and saving

- Only one map is active at a time. Markers, merges and THRU are temporary. Saving a program or sample does not save that map. Reselect the source and rerun AUTO after reloading or changing the trim elsewhere. On boot, the eight-way default matches the name **CHOP SOURCE**.
- AUTO accepts mono trims of **8,192–524,287 frames** (roughly 0.19–11.89 seconds at 44.1 kHz). Allow at least 4,096 frames per slice. Try equal divisions for a longer loop. Detection is a starting point and can miss quiet or closely spaced hits.
- ZERO, ZSTA and ZEND search up to 256 frames either way. **--** can mean no crossing was found. **LIMT** means a locked boundary or too little space. **ST** indicates stereo, **SZ** too short and **LONG** beyond the AUTO scan limit.
- A short fade near the cut helps prevent the next hit bleeding through. Listen to sustained sounds around each join before relying on seamless playback.

## Send to a delay with Output 8

**6.4 uses the individual mono output 8 jack.** The 6.3 instructions for EFFECT OUT and its eight send steps apply only to that earlier release.

1. Connect individual **8** to your delay or reverb input. Monitor the stereo outputs and the effect return. Start with the effect fully wet and its return low.
2. For a quick test, use the built-in **program 01, MIDI channel 1** sine and its **SINE SEND 8** layer. Hold a note and sweep **CC91** from 0 to 127 and back. The stereo sine stays dry. The channel 2 square bass is a separate program.
3. For your own sound, keep your original dry program. Copy the **program**, give the copy a distinct name and use the same program number, MIDI channel, samples and key ranges. Both layers must play together. Keep the dry layer off individual 8.
4. Select the send copy in **EDIT PROG → F4 OUT**. Set **mono out** to **8**, **ster.lev** to **0**, and **out8 snd** to **100** to test. Check that keygroups follow the program routing. Play a new note after a panel change. A send-only layer uses an additional voice for each note, even when its send is muted. Two mono layers can use all 16 voices with eight keys.
5. For a delay throw, send **CC91 = 0**, raise it towards **127** on the last hit and return to **0**. Let the delay tail ring over the dry part.

**Panel and MIDI.** The panel sets a per-program send from 000 to 100. CC91 affects held and new send voices on its receiving channel. All qualifying layers on that channel share the override. The panel value stays stored. CC91 zero mutes the send and keeps the override active. Save your work, reboot and stop any automatic CC91 messages to regain panel control.

**Older programs.** A layer with mono output 8 and stereo level zero now uses the send setting. If a previously routed sound is silent, check out8 snd and incoming CC91. Existing OFF and ON values correspond to 000 and 100. Save a separate version before using intermediate values with older firmware. A 6.3 program using EFFECT OUT needs the dedicated Output 8 routing above.

## Testing

Virtual slicing and gated playback were tried on a physical S1000. A hardware sweep of CC91 on individual 8 gave clean, continuous level changes. MAME tests on build 6.44 covered 48,000 note triggers across four CUT/THRU and key-release combinations, 47,800 playback checks, up to 16 active voices and 30 editor cycles. No stuck voices or changes to the source audio or sample allocation were detected at checkpoints. These checks do not measure analogue audio quality or physical MIDI timing. The private test disk and samples are excluded from this release.
