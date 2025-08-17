#!/usr/bin/env python3
"""
Surgical Snapshot Protocol - Complete system state capture
Before TraeAgent touches ANY code
"""

import os
import json
import hashlib
import time
import shutil
import subprocess
from datetime import datetime

class SurgicalSnapshotProtocol:
    def __init__(self, base_dir="."):
        self.base_dir = base_dir
        self.snapshot_dir = f"{base_dir}/surgical_safeguards/snapshots"
        self.diff_dir = f"{base_dir}/surgical_safeguards/diffs"
        
    def create_comprehensive_snapshot(self, operation_id):
        """Create complete snapshot before surgical operation"""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        snapshot_id = f"{operation_id}_{timestamp}"
        snapshot_path = f"{self.snapshot_dir}/{snapshot_id}"
        
        os.makedirs(snapshot_path, exist_ok=True)
        
        snapshot_manifest = {
            "snapshot_id": snapshot_id,
            "operation_id": operation_id,
            "timestamp": time.time(),
            "files_backed_up": [],
            "service_states": {},
            "health_baseline": {},
            "checksums": {}
        }
        
        # 1. Backup all service source files
        service_dirs = ["mrlore", "council", "orchestrator", "trae"]
        
        for service_dir in service_dirs:
            if os.path.exists(service_dir):
                service_backup = f"{snapshot_path}/{service_dir}"
                shutil.copytree(service_dir, service_backup)
                
                # Calculate checksums for all files
                for root, dirs, files in os.walk(service_backup):
                    for file in files:
                        if file.endswith('.py'):
                            file_path = os.path.join(root, file)
                            with open(file_path, 'rb') as f:
                                checksum = hashlib.sha256(f.read()).hexdigest()
                                relative_path = os.path.relpath(file_path, snapshot_path)
                                snapshot_manifest["checksums"][relative_path] = checksum
                                snapshot_manifest["files_backed_up"].append(relative_path)
        
        # 2. Capture service health states
        services = [
            ("7006", "MrLore"),
            ("8001", "Council"),
            ("9001", "Orchestrator"), 
            ("4001", "TraeAgent")
        ]
        
        for port, name in services:
            try:
                result = subprocess.run([
                    "curl", "-s", f"http://localhost:{port}/health"
                ], capture_output=True, text=True, timeout=5)
                
                if result.returncode == 0:
                    snapshot_manifest["service_states"][name] = {
                        "status": "healthy",
                        "response": result.stdout,
                        "port": port
                    }
                    snapshot_manifest["health_baseline"][name] = "operational"
                else:
                    snapshot_manifest["service_states"][name] = {
                        "status": "down",
                        "port": port
                    }
                    snapshot_manifest["health_baseline"][name] = "down"
                    
            except Exception as e:
                snapshot_manifest["service_states"][name] = {
                    "status": "error",
                    "error": str(e),
                    "port": port
                }
        
        # 3. Save snapshot manifest
        with open(f"{snapshot_path}/snapshot_manifest.json", 'w') as f:
            json.dump(snapshot_manifest, f, indent=2)
        
        print(f"✅ Snapshot created: {snapshot_id}")
        print(f"📁 Location: {snapshot_path}")
        print(f"📊 Files backed up: {len(snapshot_manifest['files_backed_up'])}")
        
        return snapshot_id, snapshot_manifest
    
    def create_diff_analysis(self, snapshot_id, current_state):
        """Create diff analysis between snapshot and current state"""
        diff_analysis = {
            "snapshot_id": snapshot_id,
            "analysis_timestamp": time.time(),
            "file_differences": [],
            "service_state_changes": [],
            "risk_assessment": "low"
        }
        
        # Analyze file differences
        snapshot_path = f"{self.snapshot_dir}/{snapshot_id}"
        if os.path.exists(f"{snapshot_path}/snapshot_manifest.json"):
            with open(f"{snapshot_path}/snapshot_manifest.json", 'r') as f:
                manifest = json.load(f)
            
            # Check for file modifications
            for file_path, original_checksum in manifest["checksums"].items():
                current_file = file_path.replace(f"{snapshot_id}/", "")
                if os.path.exists(current_file):
                    with open(current_file, 'rb') as f:
                        current_checksum = hashlib.sha256(f.read()).hexdigest()
                    
                    if current_checksum != original_checksum:
                        diff_analysis["file_differences"].append({
                            "file": current_file,
                            "status": "modified",
                            "original_checksum": original_checksum,
                            "current_checksum": current_checksum
                        })
        
        return diff_analysis
    
    def verify_rollback_capability(self, snapshot_id):
        """Verify that rollback is possible"""
        snapshot_path = f"{self.snapshot_dir}/{snapshot_id}"
        
        if not os.path.exists(snapshot_path):
            return False, "Snapshot directory missing"
        
        if not os.path.exists(f"{snapshot_path}/snapshot_manifest.json"):
            return False, "Snapshot manifest missing"
        
        try:
            with open(f"{snapshot_path}/snapshot_manifest.json", 'r') as f:
                manifest = json.load(f)
            
            # Verify all backed up files exist
            for file_path in manifest["files_backed_up"]:
                full_path = f"{snapshot_path}/{file_path}"
                if not os.path.exists(full_path):
                    return False, f"Backup file missing: {file_path}"
            
            return True, "Rollback capability verified"
            
        except Exception as e:
            return False, f"Verification error: {str(e)}"

if __name__ == "__main__":
    snapshot_protocol = SurgicalSnapshotProtocol()
    snapshot_id, manifest = snapshot_protocol.create_comprehensive_snapshot("pre_surgical_test")
    
    rollback_ok, rollback_msg = snapshot_protocol.verify_rollback_capability(snapshot_id)
    print(f"🔄 Rollback verification: {rollback_msg}")
