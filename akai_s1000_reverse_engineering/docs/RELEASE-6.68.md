# Akai S1000 Enhanced OS 6.68

Stephen tested this build on a physical S1000, including the restored variable send to individual output 8. The release includes the patch source and a **2 MiB bootable PiSCSI disk** with three demo programs.

## Cold start

1. Save your work, unzip the disk and keep an untouched backup. Attach a working copy of `HD5_S1000_OS_6.68_S1K-ENHANCED_2MiB.hds` as a SCSI hard disk on a free ID. The test setup used ID 5, LUN 0.
2. With no floppy inserted and the disk ready, power up the sampler. Check for **6.68**. The disk OS must be newer than the ROM for automatic loading. If another boot disk competes, isolate the test disk.
3. **TEST PROGRAM** is the only program at startup. For the demos, open **DISK → LOAD**, select **S1K-ENHANCED**, choose **ENTIRE VOLUME** and press **F8 GO** once. Keep the startup program. Return to **SELECT PROG** and select program **01**.

| MIDI channel | Program | Try this |
| --- | --- | --- |
| 1 | TEST PROGRAM | Play a plain sine for reference. |
| 2 | LEGATO TEST | Overlap square-wave notes. Compare a gap between notes. |
| 3 | VIRTUAL CHOP | Play MIDI notes **36–46**. The 11 markers share one mono break. THRU is on. |
| 4 | OUT8 FX SEND | Hold a sine and sweep CC91 with individual output 8 connected to an external effect. |

## Send one hit to a delay

Connect **individual output 8** to your delay or reverb. Monitor the main stereo pair separately. In **EDIT PROG → F4 OUT**, leave **mono out OFF**, keep **ster.lev** up and set **out8 snd** to **100**. This enables an extra voice for the send when polyphony permits. You can use one program for both paths. Leave room for the extra voice per sounding zone. A program with an individual output already assigned uses different routing.

**CC91** controls the send on that MIDI channel, including held notes. Start at 0, raise it for the last snare, then drop it back to 0. The echo can ring out while the dry break continues. A received value overrides the panel amount until reboot. Keep the panel send above zero for MIDI control. Setting it to **000** disables automatic pairing on new notes. The dedicated EFFECT OUT socket is separate.

6.68 moves MIDI controller storage out of the interrupt vector table. This fixes a case where ENV1 sustain could change unexpectedly and reduce chops to a brief click. In MAME, all 11 demo notes retained their stereo durations within 2 ms at send 100 and 000, including after returning to SELECT PROG. A held sine stayed steady in stereo during a CC91 sweep.

## Slice a break and keep the map

Select a mono sample in **EDIT SAMPLE → F5 ED.2 → F2 PARA**. Assign it to a program covering notes **36–51**. **NO LOOPING** follows key release through ENV1. **PLAY TO SAMPLE END** plays a one-shot.

- **F6 SLCE → F1 AUTO** suggests up to 16 cuts. For equal divisions use **F5 CHOP** on PARA to cycle through 8, 16, 4, 2 and OFF. These actions replace the current map. Play from MIDI note 36 on the existing program’s channel. CC20 leaves mapped slice starts alone.
- Use **CURSOR** to select a cut and **DATA** to move it. **ENT/PLAY** auditions the selected slice. **F5 ZERO** finds a nearby zero crossing. **F6 ZSTA** and **F7 ZEND** adjust the source sample’s actual trim.
- **F2 MRGE** joins the following hit to the selected one. **F3 THRU** plays from the marker towards the end of the sample. Switch back to **CUT** for bounded hits.
- **Save the sample** to keep the map. Saving just the program is insufficient. Programs sharing a sample share its cuts. The map needs inactive loop records 3–8. Keep a backup before editing or resaving on older systems.

## Turn virtual chops into samples

From **SLCE** press **F4** to open the render page. Select a slice with **CURSOR**. **F4 STEP** changes the editing step. **F5 END** chooses **CUT** to stop at the next marker or **THRU** to include the remaining passage. THRU can use much more RAM when rendering every slice.

| Button | Result |
| --- | --- |
| F1 ONE | Copy the selected slice to a new numbered sample. |
| F2 ALL | Make separate samples for the whole map. |
| F3 PROG | Also create program 01 on channel 3, mapped from note 36. Keygroup tuning keeps playback at the intended pitch and leaves sample root pitches intact. |
| F6 JNGL | Copy the selected hit or passage and open TIME with a fresh target name. |

Confirm with **F7** when prompted. JNGL starts at **200%** with **CYCLIC**, cycle **320** and width **10**. Adjust the settings and use **GO** on TIME to make the stretched copy. Save the new samples and program from RAM. If you hear two layers after PROG, move one program to another channel or program number.

## Normalise or adjust gain

On **PARA → F7 GAIN**, choose **NORM** for a peak of −0.5 dBFS, use ±3 or ±6 dB, or turn DATA for finer adjustment. Press **GO**, then **YES** on the same button. Wait for **WORKING** to finish. This edits the trimmed mono audio in place for every program sharing it. Make a copy first. Positive gain can clip.

## Keep glide settings

Open **EDIT PROG → F5 PTCH → F7 GLID**. Use **F5 MODE** for OFF, ON, AUTO or SH101 and adjust the time. Save the **program** to retain both settings. The demo uses SH101 and 010. For instant Reese bass changes, set time to **000** and overlap notes so the envelope keeps running. Release all keys to retrigger on the next note.

CC5, CC65 and CC68 are performance controls. Use the panel to set the saved values. Untagged programs default to OFF and 010. The extension uses six spare program bytes and avoids overwriting unrecognised data there. Keep backups for older systems.

## Build from source

With Node.js and NASM installed, use a supported stock 4.40 disk as input from the repository root.

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.68.hds" --v668
```

The builder patches a new copy of your disk. The demo programs and their samples come with the downloadable disk ZIP. For the code, choose GitHub’s **Source code** archive.
