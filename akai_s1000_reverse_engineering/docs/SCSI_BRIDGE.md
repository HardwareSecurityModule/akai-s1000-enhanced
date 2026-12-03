# Akai S1000 SCSI bridge

## Tested setup

The Windows workstation used SSH to reach a Raspberry Pi Zero 2 W running PiSCSI 24.04.01. The Pi used an ADARASCSI V2.3 B adapter. The sampler was on SCSI ID 6, LUN 0. The emulated hard disk was on ID 5, LUN 0. The Pi used initiator ID 7 for direct commands. This exact adapter completed initiator transactions.

The stock PiSCSI utility returned an INQUIRY response with generic identification fields. The Akai-specific replies below provided the protocol-level confirmation. In the installed PiSCSI version, the inquiry-only command was `sudo scsidump -i 7 -t 6 -I`.

Direct Akai commands used the Bullseye arm64 build of SCSI2Pi 6.3. Its `s2pexec` executable was extracted temporarily from the Debian archive with `dpkg-deb -x`. Extracting the binary alone avoided installing a second disk emulation service. The executor used `-B 7 -i 6:0` with bounded command timeouts. [SCSI2Pi release archives](https://www.scsi2pi.net/packages/releases/) · [s2pexec manual](https://www.scsi2pi.net/manpages/s2pexec.html)

## Service and mode restoration

The sampler was idle before each test. Each transaction recorded the attached disk, stopped PiSCSI, and verified that its main PID had exited before using the adapter as an initiator. A cleanup handler restored the sampler's communication mode and started PiSCSI even on a failed transfer. When the service restarted without its runtime attachment, the original hard disk image was reattached on ID 5 and its path, capacity, and sector size were verified with `scsictl -i 5 -c show`.

## Commands verified on the S1000

| Operation | Six-byte CDB | Payload or result |
| --- | --- | --- |
| Select MIDI transport | `09 00 01 00 00 00` | Enables MIDI-over-SCSI for the session |
| Select bulk transport | `09 00 01 01 00 00` | Enables raw sample transfer |
| Restore normal transport | `09 00 00 00 00 00` | Restores normal MIDI mode when this was the initial state |
| Send Akai SysEx | `0C 00 nn nn nn 00` | SysEx message of the specified byte length |
| Pending length | `0D 00 00 00 00 00` | Three-byte big-endian count |
| Read pending SysEx | `0E 00 nn nn nn 00` | Read the number of bytes reported by the status command |
| Bulk pending length | `0D 00 00 00 00 80` | Three-byte big-endian count |
| Bulk PCM from sampler | `0E 00 nn nn nn 80` | Read raw 16-bit little-endian PCM bytes |
| Bulk PCM to sampler | `0C 00 nn nn nn 80` | Send raw 16-bit little-endian PCM after the sampler accepts the upload request |

In the CDBs, `nn nn nn` encodes the byte length in big-endian order. For sample data, the SysEx request takes the frame count on the S1000, and the SCSI bulk CDB carries a byte length. A 256-frame mono sample transfers 512 bytes. The executor occasionally wrote extra padding to output files. Reads were bounded by the count returned by the sampler and the SysEx or PCM length was verified.

Akai SysEx frames start with `F0 47 00 <function> 48` and end with `F7`. Program and sample indices use two 7-bit bytes, low first. Header and keygroup payloads use low nibble then high nibble per decoded byte. The S1000 returned 150-byte program and keygroup blocks. Sample and program names are 12 bytes in Akai encoding. [S1000 SysEx reference](https://lakai.sourceforge.net/docs/s1000_sysex.html) · [Lakai protocol implementation](https://sources.debian.org/src/lakai/0.1-3/lakai.c/)

## Results from the physical sampler

| Operation | Verified result |
| --- | --- |
| List resident samples | `SINE`, `SQUARE`, `SAWTOOTH`, and `PULSE` |
| Download sample | `SINE.wav`, 256 frames of 16-bit mono PCM at 44.1 kHz |
| Upload sample | `SINE1` created separately from `SINE`. All 512 PCM bytes matched the WAV on readback. The user confirmed playback on the hardware. |
| Retrieve program | `TEST PROGRAM.p` contains its raw header and one keygroup. The keygroup references `SINE`. Sample audio is stored separately. |
| Clone program | `TEST SINE1` was created with its own MIDI program number and verified with the `SINE1` assignment. The original program header and keygroup matched byte for byte after upload. |

The uploaded sample and program were created in sampler RAM. They were not saved to the virtual disk as part of these tests.
