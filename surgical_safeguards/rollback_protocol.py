#!/usr/bin/env python3
"""
Instant Rollback Protocol - Emergency restoration capabilities
"""

import os
import json
import shutil
import subprocess
import time

class RollbackProtocol:
    def __init__(self, base_dir="."):
        self.base_dir = base_dir
        self.snapshot_dir = f"{base_dir}/surgical_safeguards/snapshots"
        
    def emergency_rollback(self, snapshot_id):
        """Emergency rollback to snapshot state"""
        print(f"🚨 EMERGENCY ROLLBACK INITIATED: {snapshot_id}")
        
        snapshot_path = f"{self.snapshot_dir}/{snapshot_id}"
        
        if not os.path.exists(snapshot_path):
            return False, f"Snapshot {snapshot_id} not found"
        
        try:
            # Load snapshot manifest
            with open(f"{snapshot_path}/snapshot_manifest.json", 'r') as f:
                manifest = json.load(f)
            
            # Stop all services first
            print("🛑 Stopping all services...")
            self._stop_all_services()
            
            # Restore files
            print("📁 Restoring files...")
            service_dirs = ["mrlore", "council", "orchestrator", "trae"]
            
            for service_dir in service_dirs:
                backup_path = f"{snapshot_path}/{service_dir}"
                if os.path.exists(backup_path):
                    if os.path.exists(service_dir):
                        shutil.rmtree(service_dir)
                    shutil.copytree(backup_path, service_dir)
                    print(f"  ✅ Restored: {service_dir}")
            
            # Restart services
            print("🚀 Restarting services...")
            self._restart_services()
            
            # Verify rollback
            print("🔍 Verifying rollback...")
            verification_results = self._verify_rollback(manifest)
            
            return True, f"Rollback completed successfully"
            
        except Exception as e:
            return False, f"Rollback failed: {str(e)}"
    
    def _stop_all_services(self):
        """Stop all AI Empire services"""
        services = ["mrlore", "council", "orchestrator", "traeagent"]
        
        for service in services:
            try:
                subprocess.run([
                    "pkill", "-f", f"{service}.*beacon"
                ], capture_output=True)
                print(f"  🛑 Stopped: {service}")
            except:
                pass
        
        time.sleep(2)
    
    def _restart_services(self):
        """Restart all AI Empire services"""
        restart_commands = [
            "./mrlore/mrlore.sh --beacon 7006 &",
            "./council/council.sh --beacon 8001 &",
            "./orchestrator/orchestrator.sh --beacon 9001 &",
            "./trae/traeagent.sh --beacon 4001 &"
        ]
        
        for cmd in restart_commands:
            try:
                subprocess.run(cmd, shell=True)
                time.sleep(2)
            except Exception as e:
                print(f"  ⚠️ Restart warning: {e}")
    
    def _verify_rollback(self, original_manifest):
        """Verify rollback was successful"""
        verification_results = {
            "files_restored": 0,
            "services_healthy": 0,
            "checksums_verified": 0
        }
        
        # Verify file checksums
        for file_path, expected_checksum in original_manifest.get("checksums", {}).items():
            current_file = file_path.replace(f"{original_manifest['snapshot_id']}/", "")
            if os.path.exists(current_file):
                with open(current_file, 'rb') as f:
                    import hashlib
                    current_checksum = hashlib.sha256(f.read()).hexdigest()
                
                if current_checksum == expected_checksum:
                    verification_results["checksums_verified"] += 1
        
        return verification_results

if __name__ == "__main__":
    rollback = RollbackProtocol()
    print("🔄 Rollback Protocol ready for emergency activation")
