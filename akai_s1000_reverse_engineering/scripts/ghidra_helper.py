'''
Ghidra Automation for Akai S1000 Firmware Analysis
==================================================
Tools to automate and complement Ghidra reverse engineering work.
'''

import subprocess
from pathlib import Path


# Define paths properly
GHIRDA_INSTALL = r'C:\Users\Owner\Downloads\ghidra_12.1.4_PUBLIC_20260921\ghidra_12.1.4_PUBLIC'
PROJECT_BASE = r'C:\code\s1000-delay\akai_s1000_reverse_engineering\ghidra_projects'


class GhidraController:
    '''Controls and orchestrates Ghidra operations.'''

    def __init__(self, ghidra_path=GHIRDA_INSTALL):
        self.ghidra_path = Path(ghidra_path)

    def launch(self):
        '''Launch Ghidra GUI.'''
        ghidra_run = self.ghidra_path / 'ghidraRun.bat'
        subprocess.Popen([str(ghidra_run)], cwd=str(self.ghidra_path), creationflags=subprocess.CREATE_NO_WINDOW)

    def create_project(self, project_name):
        '''Create a new Ghidra project directory with metadata.'''
        from datetime import datetime
        import json

        project_dir = Path(f'{PROJECT_BASE}/{project_name}')
        project_dir.mkdir(parents=True, exist_ok=True)

        metadata = {
            'created': datetime.now().isoformat(),
            'project': project_name,
            'target': 'Akai S1000 Professional Sampler'
        }

        (project_dir / 'metadata.json').write_text(json.dumps(metadata, indent=2))
        print(f'Project directory created: {project_dir}')
        return str(project_dir)


def main():
    import argparse
    parser = argparse.ArgumentParser(description='Ghidra automation helper for Akai S1000')
    parser.add_argument('--action', required=True, choices=['launch', 'project'], help='Action to perform')
    parser.add_argument('--file', type=str, help='Input ROM file path')
    parser.add_argument('--output', type=str, help='Output analysis file path')
    parser.add_argument('--project', type=str, help='Project name for new project directory')

    args = parser.parse_args()
    
    controller = GhidraController()
    
    if args.action == 'launch':
        print('Launching Ghidra...')
        controller.launch()
        print('Ghidra should be opening now. Good luck!')
        
    elif args.action == 'project':
        project_name = args.project or input('Enter project name: ')
        controller.create_project(project_name)


if __name__ == '__main__':
    main()
