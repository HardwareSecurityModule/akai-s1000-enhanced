## Akai S1000 Enhanced 6.1

Control sample start, the filter and ENV1 from a sequencer or MIDI controller. **CC75, CC76 and CC106 are new since 4.60.** CC74 now moves the base cutoff while keeping the programmed filter envelope and key follow active, even when you move the knob during a held note.

### MIDI controller map

All nine controls receive values from 0 to 127 independently on each MIDI channel. CC74 affects held and new notes. The other eight take effect when you play the next note.

| CC | Control | What you hear |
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

### Compatibility and installation

6.1 is a disk OS release identified as **6.10** by the sampler. It uses the diagnostic screen buffer, so the stock diagnostic monitor is unavailable. The separate BIT build assigns CC106 to bit depth. Check old automation before switching builds. This release does not include BIT.

This source release requires Node.js, NASM and your own supported stock OS 4.40 Akai hard disk image. From the repository root, build a new image with

```powershell
node akai_s1000_reverse_engineering/patches/patch-v450-hds.cjs "stock.hds" "S1000-6.10.hds" --v61
```

Keep your original disk. Save samples and programs in RAM before rebooting. Mount the new image on PiSCSI and boot without a floppy. The default build without the flag still produces 4.60.

The performance controls were tested on a physical S1000 as development build 4.69. The 6.10 image differs only in five version bytes. It booted and passed the MIDI regression in MAME. The renumbered image has yet to be auditioned on the rack.
