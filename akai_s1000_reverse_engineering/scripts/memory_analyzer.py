#!/usr/bin/env python3
"""
Memory Layout Analyzer for Akai S1000 Firmware

Analyzes ROM structure to identify memory organization, data structures,
and subsystem entry points.
"""

import re
import struct
from pathlib import Path
from typing import Dict, List, Tuple, Optional


class MemoryLayoutAnalyzer:
    """Analyze binary layout and structure."""
    
    def __init__(self, binary_path: str):
        self.binary_path = Path(binary_path)
        self.data = None
        self.size = 0
        self.maps: List[Dict] = []
        
    def load_binary(self):
        """Load the binary file."""
        if not self.binary_path.exists():
            raise FileNotFoundError(f"Binary not found: {self.binary_path}")
            
        self.data = self.binary_path.read_bytes()
        self.size = len(self.data)
        return self.data
    
    def find_regions(self, region_size: int = 256) -> List[Dict]:
        """Find potential memory regions based on patterns."""
        regions = []
        
        for i in range(0, self.size - region_size, region_size):
            region_data = self.data[i:i+region_size]
            
            # Check for empty/patterned regions (code vs data)
            unique_bytes = len(set(region_data))
            
            if unique_bytes < 4:
                continue  # Skip nearly uniform regions
                
            region = {
                'start': i,
                'end': min(i + region_size, self.size),
                'size': len(region_data),
                'unique_bytes': unique_bytes,
                'sample': region_data[:8].hex(),
                'type': self.classify_region(region_data)
            }
            regions.append(region)
            
        return regions
    
    def classify_region(self, data: bytes) -> str:
        """Classify a region as code or data."""
        # Look for ASCII strings (likely data tables)
        has_strings = False
        for i in range(len(data) - 4):
            try:
                s = data[i:i+4].decode('ascii')
                if len(s) >= 3 and not any(c.isdigit() for c in s[:2]):
                    has_strings = True
                    break
            except:
                pass
                
        # Check for branch/jump instructions (68k patterns)
        is_code_pattern = False
        for i in range(len(data) - 1):
            byte = data[i]
            if byte == 0x4E or byte == 0x20 or byte == 0x4D:  # Some common opcodes
                is_code_pattern = True
                break
        
        if has_strings:
            return "DATA"
        elif is_code_pattern:
            return "CODE"
        elif data[0] in range(0x80, 0xC0):
            return "BRANCH"
        else:
        else:
            return "UNKNOWN"
        
    def find_structures(self) -> List[Dict]:
        """Search for potential data structures."""
        structures = []
        
        sizes_to_check = [8, 16, 32, 64]
        
        for offset in range(0, self.size - max(sizes_to_check) - 1):
            for size in sizes_to_check:
                chunk = self.data[offset:offset + size]
                
                if len(chunk) >= 8:
                    offset_0 = chunk[0]
                    offset_2 = chunk[2] if len(chunk) > 2 else 0
                    offset_4 = chunk[4] if len(chunk) > 4 else 0
                    
                    if offset_2 == 0 and offset_4 != 0:
                        structures.append({
                            'offset': offset,
                            'size': size,
                            'type': f'HEADER_{offset_2}:{offset_4}',
                            'sample': chunk[:16].hex()
                        })
                
                if len(chunk) >= 6:
                    word0 = struct.unpack_from('<H', chunk, 0)[0]
                    word1 = struct.unpack_from('<H', chunk, 2)[0]
                    
                    if word0 == word1 and word0 != 0:
                        structures.append({
                            'offset': offset,
                            'size': size,
                            'type': f'POINTER_{word0:X}',
                            'sample': chunk[:8].hex()
                        })
                        
        return structures
    
    def analyze_ascii_regions(self) -> List[Tuple[int, int, str]]:
        """Find contiguous ASCII regions and classify them."""
        regions = []
        
        i = 0
        while i < self.size - 4:
            start = i
            end = i
            
            while end < self.size and ord(self.data[end]) >= 32 and ord(self.data[end]) <= 126:
                end += 1
            
            if end - start >= 5:
                try:
                    text = self.data[start:end].decode('ascii').strip()
                    
                    classification = "UNKNOWN"
                    
                    if re.search(r'^/[A-Z]/?$', text, re.IGNORECASE):
                        classification = "PATH"
                    elif re.match(r'^\$[0-9A-FX]+$', text):
                        classification = "ADDRESS"
                    elif re.search(r'[\d.]+(KB|MB|bytes|byte)', text, re.IGNORECASE):
                        classification = "SIZE"
                    elif re.match(r'^(OK|READY|ERROR|WARNING)[A-Z ]+$', text, re.IGNORECASE):
                        classification = "STATUS"
                    elif any(term in text.upper() for term in ['ARRAY', 'STRUCT', 'TABLE', 'BUFFER']):
                        classification = "DATA_TYPE"
                    
                    regions.append((start, end - start, f"'{text[:50]}...' ({classification})"))
                except:
                    pass
                    
            i = end + 1
            
        return regions
    
    def generate_analysis_report(self, output_path: str):
        """Generate comprehensive analysis report."""
        Path(output_path).parent.mkdir(parents=True, exist_ok=True)
        
        with open(output_path, 'w') as f:
            f.write("=" * 60 + "\n")
            f.write(f"Memory Layout Analysis Report\n")
            f.write(f"Binary: {self.binary_path}\n")
            f.write(f"Size: {self.size:,} bytes (${self.size:X})\n")
            f.write("=" * 60 + "\n\n")
            
            f.write("ASCII STRINGS FOUND:\n")
            f.write("-" * 40 + "\n")
            regions = self.analyze_ascii_regions()
            for start, length, label in regions[:100]:
                offset_str = f"${start:06X}"
                try:
                    sample_text = self.data[start:start+min(length, 48)].decode('ascii').replace('\n', ' ')
                    f.write(f"{offset_str} [{length:3d}b] {sample_text[:72]}\n")
                except:
                    f.write(f"{offset_str} [{length:3d}b] (unreadable)\n")
            
            f.write("\n\nMEMORY REGIONS:\n")
            f.write("-" * 40 + "\n")
            regions = self.find_regions()
            for r in regions[:50]:
                type_str = r['type'].upper()
                f.write(f"${r['start']:06X}-${r['end']:06X} ({r['size']:,}B) [{type_str}]\n")
            
            f.write("\n\nPOTENTIAL DATA STRUCTURES:\n")
            f.write("-" * 40 + "\n")
            structures = self.find_structures()
            for s in structures[:30]:
                f.write(f"${s['offset']:06X} ({s['size']:,}B) [{s['type']}]\n")
        
        print(f"Analysis complete. Report saved to: {output_path}")


def main():
    import sys
    
    if len(sys.argv) < 2:
        print("Usage: python memory_analyzer.py <binary_file> [--report]")
        sys.exit(1)
    
    binary = sys.argv[1]
    report = sys.argv[2] if '--report' in sys.argv else None
    
    try:
        analyzer = MemoryLayoutAnalyzer(binary)
        analyzer.load_binary()
        
        print(f"Loaded: {binary} ({analyzer.size:,} bytes)")
        
        ascii_regions = analyzer.analyze_ascii_regions()
        if ascii_regions:
            print(f"\nFound {len(ascii_regions)} ASCII regions")
            
            for start, length, label in ascii_regions[:10]:
                offset_str = f"${start:06X}"
                try:
                    sample = analyzer.data[start:start+min(length, 40)].decode('ascii').replace('\n', ' ').strip()
                    print(f"{offset_str}: {sample}")
                except:
                    print(f"{offset_str}: (unreadable)")
                    
        if report:
            analyzer.generate_analysis_report(report)
            
    except Exception as e:
        print(f"Error: {e}")


if __name__ == "__main__":
    main()
            return "UNKNOWN"