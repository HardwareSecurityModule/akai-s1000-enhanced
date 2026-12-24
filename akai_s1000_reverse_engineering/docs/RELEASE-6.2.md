## Akai S1000 Enhanced OS 6.2

Play a bass line with short gaps, then overlap just the notes you want to slide. **AUTO** gives each new note its own attack. **SH101** lets a whole phrase share one attack and one filter sweep. All nine MIDI controls from 6.1 are still available.

### Try it on program 02 · SQUARE TEST

Select **02 SQUARE TEST** after booting (MIDI Program Change value 1). Hold a low C, play the G above it, then release G while still holding C. The pitch slides up and back while the original envelopes keep running. Lift both keys and play again to hear a fresh attack. In a sequencer, extend the first note just past the start of the next one.

The new program uses the built-in SQUARE sample with **SH101** selected and glide time **010**. Filter frequency is **00** and ENV2 → frequency is **+50**. Program **01 TEST PROGRAM** keeps its sine wave and normal polyphony.

| Envelope | Attack | Decay | Sustain | Release |
| --- | ---: | ---: | ---: | ---: |
| ENV1 · amplitude | 10 | 90 | 40 | 45 |
| ENV2 · filter | 10 | 63 | 40 | 30 |

### Choose how notes connect

Open **EDIT PROG → PTCH → F7 GLID**. Press **F5 MODE** to cycle through the four modes. Use CURSOR to select Mode or Time and DATA to change it. F1–F4 adjust time by −10, −1, +1 and +10. F8 returns to PTCH.

| Mode | What you hear |
| --- | --- |
| OFF | Each note starts at its own pitch. |
| ON | Each new note glides from the previous pitch, even across a gap. |
| AUTO | Only overlapping notes glide. Each starts a new voice with fresh envelopes. |
| SH101 | The program plays mono. Overlapping notes retune the running sample without restarting ENV1 or ENV2. Release the newest key to return to the last key still down. |

SH101 keeps the first note’s sample, keygroup and velocity through the phrase. Try a sustained loop for long lines. A one-shot can run out. Leaving SH101 restores the program’s original polyphony. The stored polyphony value stays unchanged. Glide edits last for the session. The sampler remembers up to 16 held keys per MIDI channel.

### Sequence the glide

| MIDI CC | Function |
| --- | --- |
| 5 | Glide time, 0–127. Higher values give longer slides. |
| 65 | 0–63 disables the slide, 64–127 enables it. In SH101, disabling the slide keeps mono legato for instant pitch changes. |
| 68 | With glide enabled, 0–63 selects every-note glide and 64–127 selects overlap-only glide. Select SH101 on the panel. |

These overrides follow the MIDI channel across program changes and leave the panel values unchanged. To hear the factory patch as programmed, start without controller snapshots. Reboot to clear overrides after saving your work.

### Build and boot

The sampler displays **6.20**. This source release requires Node.js, NASM and your own supported stock 4.40 hard disk image. From the repository root, build a separate disk with

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.20.hds" --v62
```

Keep the original disk. Save samples and programs in RAM before rebooting. Mount the new disk on PiSCSI and boot without a floppy. The stock diagnostic monitor is unavailable. BIT remains a separate build.

Glide, AUTO, the panel controls and SH101 legato were tested on a physical S1000 during development. The release build passed the MAME tests for controllers, glide, panel operation, legato and both factory programs.
