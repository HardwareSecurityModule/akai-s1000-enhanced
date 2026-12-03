#!/usr/bin/env python3
"""
Akai S1000 ROM Dump Creator / Analyzer

This script helps extract and analyze ROM contents from hardware
or existing dump files.

Usage:
    python scripts/analyze_rom.py -i dumps/main.bin
    python scripts/analyze_rom.py --extract outputs/strings.txt
"""

import os
import sys
import argparse
from pathlib import Path
import struct


class ROMAnalyzer:
    """Main class for ROM analysis operations."""
    
    def __init__(self, rom_path: str):
        self.rom_path = Path(rom_path)
        self.data = None
        self.size = 0
        
    def load_rom(self):
        """Load ROM file into memory."""
        if not self.rom_path.exists():
            raise FileNotFoundError(f"ROM file not found: {self.rom_path}")
        
        self.data = self.rom_path.read_bytes()
        self.size = len(self.data)
        print(f"Loaded ROM: {self.rom_path} ({self.size:,} bytes)")
        
    def get_file_info(self):
        """Extract basic file information."""
        info = {}
        
        # Magic bytes (first 16 bytes)
        magic = self.data[:16].hex()
        info['magic_bytes'] = magic
        
        # Check for known ROM signatures
        if self.data.startswith(b'AKAI'):
            info['vendor'] = 'Akai Professional'
        
        # Header analysis
        if self.size >= 256:
            header_16 = bytes.fromhex(self.data[0:32].hex())
            info['header_16b'] = {i: f"{b:02X}" for i, b in enumerate(header_16)}
        
        return info
    
    def extract_ascii_strings(self, min_length=4):
        """Extract ASCII strings from binary data."""
        strings = []
        current_string = ""
        
        for byte in self.data:
            if 32 <= byte <= 126:  # Printable ASCII
                current_string += chr(byte)
            else:
                if len(current_string) >= min_length:
                    strings.append(current_string)
                current_string = ""
        
        if len(current_string) >= min_length:
            strings.append(current_string)
            
        return strings
    
    def analyze_vectors(self):
        """Analyze interrupt vector table at start of ROM."""
        vectors = {}
        
        if self.size >= 16:
            # Vector table layout (varies by architecture)
            # Example for 68k: reset at $0000, vectors at $0004-000C
            
            # Reset vector (words 0x000-0x001)
            reset_addr = int(self.data[0:2].hex(), 16) if self.size >= 2 else 0
            vectors['reset_vector'] = f"${reset_addr:04X}"
            
            # NMI vector (words 0x002-0x003)  
            nmi_addr = int(self.data[4:6].hex(), 16) if self.size >= 6 else 0
            vectors['nmi_vector'] = f"${nmi_addr:04X}"
        
        return vectors
    
    def find_patterns(self, patterns):
        """Search for specific byte patterns."""
        results = {}
        
        for name, pattern in patterns.items():
            try:
                indices = [i for i in range(len(self.data) - len(pattern)) 
                          if self.data[i:i+len(pattern)] == pattern]
                if indices:
                    results[name] = {
                        'found': True,
                        'first_index': indices[0],
                        'all_indices': indices[:10]  # Limit to first 10 occurrences
                    }
                else:
                    results[name] = {'found': False}
            except TypeError:
                results[name] = {'found': False}
                
        return results
    
    def save_analysis(self, output_dir: str = "outputs"):
        """Save analysis results to files."""
        Path(output_dir).mkdir(parents=True, exist_ok=True)
        
        # Save strings
        strings = self.extract_ascii_strings()
        with open(Path(output_dir) / "strings.txt", 'w') as f:
            for s in strings[:5000]:  # Limit to first 5000 strings
                f.write(f"{s}\n")
        
        print(f"Saved {len(strings)} ASCII strings to outputs/strings.txt")


def main():
    parser = argparse.ArgumentParser(description="Akai S1000 ROM Analyzer")
    parser.add_argument('-i', '--input', required=True, help='Input ROM file')
    parser.add_argument('-o', '--output', default='outputs', help='Output directory')
    parser.add_argument('--extract', action='store_true', help='Extract ASCII strings')
    parser.add_argument('--info', action='store_true', help='Show file information')
    parser.add_argument('--vectors', action='store_true', help='Analyze interrupt vectors')
    
    args = parser.parse_args()
    
    try:
        analyzer = ROMAnalyzer(args.input)
        
        if not os.path.exists(args.output):
            os.makedirs(args.output)
            
        # Load ROM
        analyzer.load_rom()
        
        # Get and display file info
        info = analyzer.get_file_info()
        print("\n=== File Information ===")
        for key, value in info.items():
            if isinstance(value, dict):
                print(f"{key}:")
                for k, v in value.items():
                    print(f"  {k}: {v}")
            else:
                print(f"{key}: {value}")
        
        # Extract strings if requested
        if args.extract:
            analyzer.save_analysis(args.output)
            
        # Analyze vectors if requested
        if args.vectors:
            vectors = analyzer.analyze_vectors()
            print("\n=== Interrupt Vectors ===")
            for key, value in vectors.items():
                print(f"{key}: {value}")
                
        print("\nAnalysis complete!")
        
    except Exception as e:
        print(f"Error: {e}")
        sys.exit(1)


if __name__ == "__main__":
    main()