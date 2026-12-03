'''
Quick Reference: Ghidra for Akai S1000
======================================
    
COMMANDS
--------
Launch Ghidra:
  C:\Users\Owner\Downloads\ghidra_12.1.4_PUBLIC_20260921\ghidra_12.1.4_PUBLIC\ghidraRun.bat

Create Project Directory:
  python scripts/ghidra_helper.py --action project --project s1000_firmware

Extract Strings (pre-analysis):
  python scripts/analyze_rom.py -i mame/roms/Akai_S1000_OS4.3.img --extract

Test the helper script:
  python ghidra_helper.py --help
  
'''
print(__doc__)
