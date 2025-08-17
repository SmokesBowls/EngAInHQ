#!/usr/bin/env python3
"""
Surgical POST Routing Repair - Fix POST handlers after injection
"""

import re
import os
import shutil

def repair_post_routing(service_file):
    """Repair POST routing in service file"""
    
    if not os.path.exists(service_file):
        return False, f"File not found: {service_file}"
    
    # Read the file
    with open(service_file, 'r') as f:
        content = f.read()
    
    # Check if ZW functions exist
    if 'handle_zw_examine' not in content:
        return False, "ZW functions not found - injection incomplete"
    
    # Create backup
    backup_path = f"{service_file}.post_repair_backup"
    shutil.copy2(service_file, backup_path)
    
    # Strategy 1: If do_POST exists, ensure it calls zw_enhanced_do_POST
    if 'def do_POST(self):' in content:
        # Replace the do_POST method to call our enhanced version
        content = re.sub(
            r'def do_POST\(self\):\s*\n(\s+)',
            r'def do_POST(self):\n\1return zw_enhanced_do_POST(self)\n\n\1# Original do_POST (renamed)\n\1def original_do_POST(self):\n\1',
            content
        )
    
    # Strategy 2: If no do_POST exists, add one
    elif 'def do_POST(self):' not in content:
        # Find the class definition and add do_POST method
        if 'class ' in content and 'Handler' in content:
            # Find end of __init__ or first method to insert after
            class_insertion_point = content.find('class ')
            
            # Find a good insertion point (after __init__ or first method)
            lines = content.split('\n')
            insertion_line = -1
            
            for i, line in enumerate(lines):
                if 'class ' in line and 'Handler' in line:
                    # Look for end of __init__ or first method
                    for j in range(i + 1, len(lines)):
                        if lines[j].strip().startswith('def ') and 'def __init__' not in lines[j]:
                            insertion_line = j
                            break
                        elif lines[j].strip().startswith('def __init__'):
                            # Find end of __init__
                            for k in range(j + 1, len(lines)):
                                if lines[k].strip().startswith('def ') or (lines[k].strip() and not lines[k].startswith('    ')):
                                    insertion_line = k
                                    break
                            break
                    break
            
            if insertion_line > 0:
                # Insert do_POST method
                post_method = [
                    '    def do_POST(self):',
                    '        """Enhanced POST handler with ZW Ascension"""',
                    '        return zw_enhanced_do_POST(self)',
                    ''
                ]
                
                for line in reversed(post_method):
                    lines.insert(insertion_line, line)
                
                content = '\n'.join(lines)
    
    # Write the repaired content
    with open(service_file, 'w') as f:
        f.write(content)
    
    return True, f"POST routing repaired, backup: {backup_path}"

# Repair all service files
service_files = [
    'mrlore/mrlore.sh',
    'council/council.sh', 
    'orchestrator/orchestrator.sh'
]

repair_results = []

for service_file in service_files:
    success, message = repair_post_routing(service_file)
    repair_results.append({
        'file': service_file,
        'success': success,
        'message': message
    })
    print(f"{'✅' if success else '❌'} {service_file}: {message}")

print(f"\nRepair completed: {sum(1 for r in repair_results if r['success'])}/{len(repair_results)} successful")
