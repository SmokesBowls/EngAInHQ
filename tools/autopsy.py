#!/usr/bin/env python3
"""
EngAInHQ Autopsy Kit - Repository Intelligence Scanner
Forces every service to confess what it actually does

Usage:
    python3 tools/autopsy.py --scan-repo
    python3 tools/autopsy.py --probe-services  
    python3 tools/autopsy.py --full-autopsy
    python3 tools/autopsy.py --output-caps > ENGAINHQ_CAPS.md
"""

import os
import sys
import json
import subprocess
import requests
import argparse
from pathlib import Path
from datetime import datetime
from typing import Dict, List, Any
import yaml

class EngAInHQAutopsy:
    def __init__(self, repo_root: str = "."):
        self.repo_root = Path(repo_root)
        self.findings = {
            "entrypoints": [],
            "services": [],
            "ports": [],
            "configs": [],
            "dead_code": [],
            "runtime_services": [],
            "timestamp": datetime.now().isoformat()
        }
        
    def scan_repo(self):
        """Phase 1: Static code analysis"""
        print("🔍 Scanning repository for services and entrypoints...")
        
        # Find entrypoints
        self._find_entrypoints()
        
        # Find web services
        self._find_web_services()
        
        # Find configurations
        self._find_configs()
        
        # Find dead code
        self._find_dead_code()
        
        return self.findings
    
    def _find_entrypoints(self):
        """Find all executable entrypoints"""
        patterns = [
            r'if __name__ == ["\']__main__["\']',
            r'argparse\.',
            r'click\.command',
            r'def main\('
        ]
        
        for pattern in patterns:
            try:
                result = subprocess.run([
                    'rg', '-n', '--hidden', '-S', pattern
                ], cwd=self.repo_root, capture_output=True, text=True)
                
                for line in result.stdout.strip().split('\n'):
                    if line:
                        file_path, line_num, content = line.split(':', 2)
                        self.findings["entrypoints"].append({
                            "file": file_path,
                            "line": line_num,
                            "content": content.strip(),
                            "pattern": pattern
                        })
            except Exception as e:
                print(f"⚠️  Error scanning for {pattern}: {e}")
    
    def _find_web_services(self):
        """Find web services and their ports"""
        web_patterns = [
            r'FastAPI|Flask|uvicorn',
            r'@app\.route|add_api_route',
            r'run\(host=.*port=|PORT=',
            r'http://|https://',
            r'/health|/status|/metrics|/describe',
            r'socket\.|asyncio\.|websocket'
        ]
        
        for pattern in web_patterns:
            try:
                result = subprocess.run([
                    'rg', '-n', '--hidden', '-S', pattern
                ], cwd=self.repo_root, capture_output=True, text=True)
                
                for line in result.stdout.strip().split('\n'):
                    if line:
                        file_path, line_num, content = line.split(':', 2)
                        self.findings["services"].append({
                            "file": file_path,
                            "line": line_num,
                            "content": content.strip(),
                            "pattern": pattern
                        })
            except Exception as e:
                print(f"⚠️  Error scanning for {pattern}: {e}")
    
    def _find_configs(self):
        """Find configuration files and environment variables"""
        # Find config files
        config_patterns = ['.env*', '*.env', '*.yml', '*.yaml', 'docker-compose.yml']
        
        for pattern in config_patterns:
            for file_path in self.repo_root.rglob(pattern):
                if file_path.is_file():
                    self.findings["configs"].append({
                        "file": str(file_path.relative_to(self.repo_root)),
                        "type": "config_file",
                        "size": file_path.stat().st_size
                    })
        
        # Find environment variable usage
        try:
            result = subprocess.run([
                'rg', '-n', '--hidden', '-S', 
                r'export .*=|os\.environ\[|dotenv|pydantic\.BaseSettings|yaml\.safe_load'
            ], cwd=self.repo_root, capture_output=True, text=True)
            
            for line in result.stdout.strip().split('\n'):
                if line:
                    file_path, line_num, content = line.split(':', 2)
                    self.findings["configs"].append({
                        "file": file_path,
                        "line": line_num,
                        "content": content.strip(),
                        "type": "env_usage"
                    })
        except Exception as e:
            print(f"⚠️  Error scanning for env vars: {e}")
    
    def _find_dead_code(self):
        """Find dead code markers"""
        dead_patterns = [
            'TODO', 'FIXME', 'DEPRECATED', 'WIP', 'PLACEHOLDER', 
            'pass$', 'raise NotImplementedError'
        ]
        
        for pattern in dead_patterns:
            try:
                result = subprocess.run([
                    'rg', '-n', '--hidden', '-S', pattern
                ], cwd=self.repo_root, capture_output=True, text=True)
                
                for line in result.stdout.strip().split('\n'):
                    if line:
                        file_path, line_num, content = line.split(':', 2)
                        self.findings["dead_code"].append({
                            "file": file_path,
                            "line": line_num,
                            "content": content.strip(),
                            "marker": pattern,
                            "severity": "high" if pattern in ['DEPRECATED', 'NotImplementedError'] else "medium"
                        })
            except Exception as e:
                print(f"⚠️  Error scanning for {pattern}: {e}")
    
    def probe_services(self, ports: List[int] = None):
        """Phase 2: Runtime service probing"""
        print("🔌 Probing runtime services...")
        
        if ports is None:
            ports = [8000, 8010, 8012, 8015, 8080, 8090, 8800, 8880]
        
        # Check listening ports
        self._check_listening_ports()
        
        # Probe service endpoints
        for port in ports:
            self._probe_service_port(port)
    
    def _check_listening_ports(self):
        """Check what's actually listening"""
        try:
            result = subprocess.run([
                'ss', '-ltnp'
            ], capture_output=True, text=True)
            
            for line in result.stdout.split('\n'):
                if ':80' in line or ':8' in line and '8' in line:
                    self.findings["ports"].append({
                        "raw": line.strip(),
                        "type": "listening"
                    })
        except Exception as e:
            print(f"⚠️  Error checking ports: {e}")
    
    def _probe_service_port(self, port: int):
        """Probe a specific port for service info"""
        base_url = f"http://127.0.0.1:{port}"
        endpoints = ['/health', '/status', '/describe', '/metrics', '/']
        
        service_info = {
            "port": port,
            "responsive": False,
            "endpoints": [],
            "description": None
        }
        
        for endpoint in endpoints:
            try:
                response = requests.get(f"{base_url}{endpoint}", timeout=2)
                service_info["responsive"] = True
                service_info["endpoints"].append({
                    "path": endpoint,
                    "status": response.status_code,
                    "content_type": response.headers.get('content-type', ''),
                    "size": len(response.content)
                })
                
                # Try to get service description
                if endpoint == '/describe' and response.status_code == 200:
                    try:
                        service_info["description"] = response.json()
                    except:
                        service_info["description"] = response.text[:200]
                        
            except requests.RequestException:
                continue
        
        if service_info["responsive"]:
            self.findings["runtime_services"].append(service_info)
    
    def generate_self_describe_code(self, service_type: str = "fastapi"):
        """Generate code to add /describe endpoints"""
        if service_type == "fastapi":
            return '''
# Add to FastAPI services
from fastapi import FastAPI
from fastapi.routing import APIRoute
import os, sys, inspect

@app.get("/describe")
def describe():
    routes = [{"path": r.path, "methods": list(r.methods)} for r in app.routes if isinstance(r, APIRoute)]
    return {
        "service": os.getenv("SERVICE_NAME", "unknown"),
        "version": os.getenv("SERVICE_VERSION", "0.0.0"),
        "env": {k:v for k,v in os.environ.items() if k.startswith(("C5_","MRLORE_","CLUTTER_","ENGAIN_","PORT"))},
        "routes": routes,
        "entrypoint": sys.argv[:2],
        "source_file": inspect.getsourcefile(describe)
    }
'''
        else:  # bash
            return '''
# Add to bash/CLI scripts
if [[ "$1" == "--describe" ]]; then
  echo "name=$(basename "$0")"
  echo "usage: $(grep -E '^# *Usage:' -m1 "$0" | sed 's/^# *Usage: //')"
  echo "requires: $(grep -E '^# *Requires:' -m1 "$0" | sed 's/^# *Requires: //')"
  echo "env: $(grep -Eo '\\$[A-Z_][A-Z0-9_]+' "$0" | sort -u | tr '\\n' ' ')"
  exit 0
fi
'''
    
    def output_caps_markdown(self):
        """Generate ENGAINHQ_CAPS.md format"""
        caps = f"""# EngAInHQ CAPABILITIES MATRIX

Generated: {self.findings['timestamp']}

## DISCOVERED SERVICES

"""
        
        # Group services by port
        service_by_port = {}
        for service in self.findings["runtime_services"]:
            port = service["port"]
            service_by_port[port] = service
        
        for port, service in service_by_port.items():
            caps += f"""### Service on Port {port}
- **Status**: {'🟢 LIVE' if service['responsive'] else '🔴 DOWN'}
- **Endpoints**: {', '.join([ep['path'] for ep in service['endpoints']])}
- **Description**: {service.get('description', 'MISSING - needs /describe endpoint')}

"""
        
        caps += """## DISCOVERED ENTRYPOINTS

"""
        
        # Group entrypoints by file
        entrypoint_files = set(ep["file"] for ep in self.findings["entrypoints"])
        for file in sorted(entrypoint_files):
            file_entrypoints = [ep for ep in self.findings["entrypoints"] if ep["file"] == file]
            caps += f"""### {file}
- **Patterns Found**: {len(file_entrypoints)}
- **Promotable**: {'❓ NEEDS REVIEW' if file_entrypoints else '❌ NO ENTRYPOINT'}

"""
        
        caps += """## DEAD CODE AUDIT

"""
        
        # Group by severity
        high_severity = [dc for dc in self.findings["dead_code"] if dc["severity"] == "high"]
        medium_severity = [dc for dc in self.findings["dead_code"] if dc["severity"] == "medium"]
        
        caps += f"""- **High Priority Cleanup**: {len(high_severity)} items
- **Medium Priority**: {len(medium_severity)} items

"""
        
        caps += """## PROMOTION CHECKLIST

For each service to graduate to EngAInHQ:

- [ ] Has `/health` endpoint returning 200 
- [ ] Has `/describe` endpoint with service metadata
- [ ] Runs with `--dry-run` and `--verbose` flags
- [ ] Documents all environment variables with defaults
- [ ] Ships with smoke test (curl or CLI)
- [ ] Has idempotent start/stop (no orphan ports)
- [ ] Writes logs to known location

## NEXT ACTIONS

1. Add `/describe` endpoints to services missing them
2. Clean up high-severity dead code
3. Document environment contracts
4. Create smoke tests for each service
5. Set up centralized logging

"""
        return caps
    
    def full_autopsy(self):
        """Run complete autopsy: scan + probe + report"""
        print("🏥 Running full EngAInHQ autopsy...")
        
        self.scan_repo()
        self.probe_services()
        
        return {
            "findings": self.findings,
            "summary": {
                "entrypoints_found": len(self.findings["entrypoints"]),
                "services_found": len(set(ep["file"] for ep in self.findings["services"])),
                "runtime_services": len(self.findings["runtime_services"]),
                "config_files": len([c for c in self.findings["configs"] if c["type"] == "config_file"]),
                "dead_code_items": len(self.findings["dead_code"]),
                "promotion_candidates": len(self.findings["runtime_services"])
            },
            "caps_markdown": self.output_caps_markdown()
        }

def main():
    parser = argparse.ArgumentParser(description="EngAInHQ Autopsy Kit")
    parser.add_argument("--scan-repo", action="store_true", help="Scan repository for services")
    parser.add_argument("--probe-services", action="store_true", help="Probe running services")  
    parser.add_argument("--full-autopsy", action="store_true", help="Complete analysis")
    parser.add_argument("--output-caps", action="store_true", help="Output capabilities markdown")
    parser.add_argument("--output-json", action="store_true", help="Output raw JSON findings")
    parser.add_argument("--repo-root", default=".", help="Repository root path")
    
    args = parser.parse_args()
    
    autopsy = EngAInHQAutopsy(args.repo_root)
    
    if args.full_autopsy:
        result = autopsy.full_autopsy()
        if args.output_json:
            print(json.dumps(result, indent=2))
        else:
            print(result["caps_markdown"])
            print(f"\n📊 SUMMARY:")
            for key, value in result["summary"].items():
                print(f"  {key}: {value}")
                
    elif args.scan_repo:
        findings = autopsy.scan_repo()
        print(json.dumps(findings, indent=2))
        
    elif args.probe_services:
        autopsy.probe_services()
        print(json.dumps(autopsy.findings["runtime_services"], indent=2))
        
    elif args.output_caps:
        autopsy.scan_repo()
        autopsy.probe_services()
        print(autopsy.output_caps_markdown())
        
    else:
        parser.print_help()

if __name__ == "__main__":
    main()