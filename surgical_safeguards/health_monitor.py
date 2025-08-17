#!/usr/bin/env python3
"""
Continuous Health Monitoring - Monitor services during surgical operations
"""

import time
import requests
import json
import threading
from datetime import datetime

class HealthMonitor:
    def __init__(self):
        self.monitoring = False
        self.health_history = []
        self.alert_thresholds = {
            "response_time": 5.0,  # seconds
            "failure_rate": 0.2,   # 20%
            "consecutive_failures": 3
        }
        
    def start_monitoring(self, duration_minutes=10):
        """Start continuous health monitoring"""
        self.monitoring = True
        print(f"💓 Health monitoring started for {duration_minutes} minutes")
        
        monitor_thread = threading.Thread(
            target=self._monitor_loop,
            args=(duration_minutes,)
        )
        monitor_thread.daemon = True
        monitor_thread.start()
        
        return monitor_thread
    
    def _monitor_loop(self, duration_minutes):
        """Continuous monitoring loop"""
        services = [
            ("7006", "MrLore"),
            ("8001", "Council"), 
            ("9001", "Orchestrator"),
            ("4001", "TraeAgent")
        ]
        
        end_time = time.time() + (duration_minutes * 60)
        
        while self.monitoring and time.time() < end_time:
            health_snapshot = {
                "timestamp": time.time(),
                "services": {}
            }
            
            for port, name in services:
                health_snapshot["services"][name] = self._check_service_health(port, name)
            
            self.health_history.append(health_snapshot)
            
            # Check for alerts
            self._check_health_alerts(health_snapshot)
            
            time.sleep(10)  # Check every 10 seconds
        
        self.monitoring = False
        print("💓 Health monitoring completed")
    
    def _check_service_health(self, port, name):
        """Check individual service health"""
        try:
            start_time = time.time()
            response = requests.get(f"http://localhost:{port}/health", timeout=5)
            response_time = time.time() - start_time
            
            return {
                "status": "healthy" if response.status_code == 200 else "degraded",
                "response_time": response_time,
                "status_code": response.status_code,
                "timestamp": time.time()
            }
            
        except Exception as e:
            return {
                "status": "failed",
                "error": str(e),
                "response_time": None,
                "timestamp": time.time()
            }
    
    def _check_health_alerts(self, health_snapshot):
        """Check for health alerts and trigger rollback if needed"""
        failed_services = []
        degraded_services = []
        
        for service_name, health in health_snapshot["services"].items():
            if health["status"] == "failed":
                failed_services.append(service_name)
            elif health["status"] == "degraded":
                degraded_services.append(service_name)
        
        # Alert conditions
        if len(failed_services) >= 2:
            print(f"🚨 CRITICAL ALERT: Multiple services failed: {failed_services}")
            return "CRITICAL"
        elif len(failed_services) >= 1:
            print(f"⚠️ WARNING: Service failed: {failed_services}")
            return "WARNING"
        
        return "NORMAL"
    
    def get_health_report(self):
        """Generate health report"""
        if not self.health_history:
            return {"status": "No monitoring data"}
        
        latest = self.health_history[-1]
        
        report = {
            "monitoring_duration": len(self.health_history) * 10,  # seconds
            "latest_status": latest,
            "service_summary": {}
        }
        
        # Calculate service statistics
        for service_name in latest["services"]:
            service_data = [h["services"][service_name] for h in self.health_history]
            
            healthy_count = sum(1 for s in service_data if s["status"] == "healthy")
            total_count = len(service_data)
            
            report["service_summary"][service_name] = {
                "health_percentage": (healthy_count / total_count) * 100,
                "total_checks": total_count,
                "current_status": latest["services"][service_name]["status"]
            }
        
        return report

if __name__ == "__main__":
    monitor = HealthMonitor()
    print("💓 Health Monitor ready for surgical operation monitoring")
