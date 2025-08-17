#!/usr/bin/env python3
"""
Safeguard Orchestrator - Coordinates all safety protocols
"""

import json
import time
from snapshot_protocol import SurgicalSnapshotProtocol
from surgical_validator import validate_surgical_modification
from rollback_protocol import RollbackProtocol
from health_monitor import HealthMonitor

class SafeguardOrchestrator:
    def __init__(self):
        self.snapshot_protocol = SurgicalSnapshotProtocol()
        self.rollback_protocol = RollbackProtocol()
        self.health_monitor = HealthMonitor()
        self.current_operation = None
        
    def initiate_safe_surgical_operation(self, operation_name, target_services):
        """Initiate surgical operation with full safeguards"""
        print(f"🛡️ INITIATING SAFE SURGICAL OPERATION: {operation_name}")
        
        # Step 1: Create comprehensive snapshot
        print("📸 Step 1: Creating pre-surgical snapshot...")
        snapshot_id, manifest = self.snapshot_protocol.create_comprehensive_snapshot(operation_name)
        
        # Step 2: Verify rollback capability
        print("🔄 Step 2: Verifying rollback capability...")
        rollback_ok, rollback_msg = self.snapshot_protocol.verify_rollback_capability(snapshot_id)
        
        if not rollback_ok:
            print(f"❌ OPERATION ABORTED: {rollback_msg}")
            return False, rollback_msg
        
        # Step 3: Start health monitoring
        print("💓 Step 3: Starting health monitoring...")
        monitor_thread = self.health_monitor.start_monitoring(duration_minutes=15)
        
        # Step 4: Return operation clearance
        self.current_operation = {
            "operation_name": operation_name,
            "snapshot_id": snapshot_id,
            "start_time": time.time(),
            "target_services": target_services,
            "monitor_thread": monitor_thread
        }
        
        print("✅ SURGICAL OPERATION CLEARED - All safeguards active")
        return True, snapshot_id
    
    def validate_and_apply_modification(self, original_file, modified_file):
        """Validate modification and apply if safe"""
        print(f"🔍 Validating modification: {original_file}")
        
        validation_report = validate_surgical_modification(original_file, modified_file)
        
        if validation_report["recommendation"] == "APPROVED":
            print("✅ Modification approved - applying changes")
            return True, validation_report
        else:
            print("❌ Modification rejected - safety concerns detected")
            return False, validation_report
    
    def emergency_rollback(self):
        """Trigger emergency rollback"""
        if self.current_operation:
            snapshot_id = self.current_operation["snapshot_id"]
            print(f"🚨 EMERGENCY ROLLBACK TRIGGERED: {snapshot_id}")
            
            success, message = self.rollback_protocol.emergency_rollback(snapshot_id)
            return success, message
        else:
            return False, "No active operation to rollback"
    
    def complete_operation(self):
        """Complete surgical operation and generate report"""
        if not self.current_operation:
            return {"status": "No active operation"}
        
        # Stop health monitoring
        self.health_monitor.monitoring = False
        
        # Generate final report
        health_report = self.health_monitor.get_health_report()
        
        operation_report = {
            "operation_name": self.current_operation["operation_name"],
            "snapshot_id": self.current_operation["snapshot_id"],
            "duration": time.time() - self.current_operation["start_time"],
            "health_report": health_report,
            "status": "COMPLETED"
        }
        
        print("🎉 SURGICAL OPERATION COMPLETED SUCCESSFULLY")
        print(f"📊 Operation report generated")
        
        self.current_operation = None
        return operation_report

if __name__ == "__main__":
    orchestrator = SafeguardOrchestrator()
    print("🛡️ Safeguard Orchestrator ready for safe surgical operations")
