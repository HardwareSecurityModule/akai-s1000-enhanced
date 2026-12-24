## Akai S1000 Enhanced OS 6.3

Send just the last note of a phrase to a delay, or give each program its own reverb level. **EFCT OUT** now goes from **000 to 100**. **CC91** changes the send while notes are playing, without restarting the sample or changing the stereo level.

### Try a delay throw

1. Connect the S1000’s **EFFECT OUT** to an external delay. Monitor the stereo outputs and the delay return. Set the delay to fully wet when mixing it alongside the dry sound.
2. Leave **program 01** selected. Play the sine on MIDI channel 1 or the SH101 square bass on channel 2. No Program Change is needed.
3. On the channel you’re playing, send **CC91 = 0**. Raise it to **127** on the note you want to echo, then send **0** again. The delay tail can ring out while the next notes stay dry.

### Panel settings and MIDI overrides

- **Per program** — Select the program, open **EDIT PROG → F4 OUT**, then set **EFCT OUT**. Play a new note to hear the change. Existing OFF and ON settings become 000 and 100.
- **Per MIDI channel** — CC91 affects held and new notes on the receiving channel. Programs sharing a channel share the override. Other channels keep their own settings.
- **Returning to the panel** — CC91 leaves the displayed program value alone. Sending zero mutes the send and keeps the override active. To restore panel control, save your work, reboot and stop your sequencer from resending CC91. Check for automatic reverb sends when opening a session.

The mixer has eight send settings including off. Nearby values can sound identical. The numbers select steps and do not specify measured gain percentages.

| EFCT OUT | CC91 | Send step |
| --- | --- | --- |
| 000–007 | 0–15 | 0 · off |
| 008–021 | 16–31 | 1 |
| 022–035 | 32–47 | 2 |
| 036–049 | 48–63 | 3 |
| 050–064 | 64–79 | 4 |
| 065–078 | 80–95 | 5 |
| 079–092 | 96–111 | 6 |
| 093–100 | 112–127 | 7 · full |

**Listen to all eight steps.** Import [S1000-CC91.mid](https://github.com/HardwareSecurityModule/akai-s1000-enhanced/raw/refs/tags/v6.3/akai_s1000_reverse_engineering/docs/S1000-CC91.mid) into your sequencer and route it to channel 1. Monitor EFFECT OUT directly. The file holds one sine note, raises the send every two beats and finishes with CC91 at zero.

### Build and boot

The sampler displays **6.30**. Download the source for **v6.3**. You’ll need Node.js, NASM and your own supported stock Akai OS 4.40 hard disk image. Run this from the repository root to create a new image.

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.30.hds" --v63
```

Keep your original disk and save samples and programs in RAM before rebooting. Mount the new image on PiSCSI and boot without a floppy. For the previous stable 6.28 build, use `--v628` with a different output filename.

**Program compatibility.** Save programs with intermediate sends under new names. Older systems expect an on/off switch and may interpret intermediate settings incorrectly. Use 000 or 100 for programs shared with older systems. As in 6.2, the stock diagnostic monitor is unavailable and BIT is a separate build.

**Hardware tested.** The variable effects send was confirmed on a physical Akai S1000 running 6.29. The 6.30 release differs only in its version identifiers. Six MAME checks covered effects routing, the OUTPUT page, channel isolation, the earlier MIDI controls, glide modes and panel operation.
