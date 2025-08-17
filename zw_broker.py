#!/usr/bin/env python3
"""
ZW Universal Broker - The Master Orchestrator
Coordinates multiple AI domains from a single ZW request
"""

from flask import Flask, request, jsonify, send_file
import requests
import json
import tempfile
import zipfile
from pathlib import Path
from typing import Dict, List, Any, Optional
import uuid
import asyncio
import aiohttp
from concurrent.futures import ThreadPoolExecutor
import time

app = Flask(__name__)

class ZWBroker:
    def __init__(self):
        # Registry of available engines
        self.engines = {
            "tts": {"url": "http://localhost:5000", "profiles": []},
            "code": {"url": "http://localhost:5001", "profiles": []},
            "image": {"url": "http://localhost:5002", "profiles": []},  # Future
            "game": {"url": "http://localhost:5003", "profiles": []}    # Future
        }
        
        self.broker_root = Path("./broker_artifacts")
        self.broker_root.mkdir(exist_ok=True)
        
    async def discover_engines(self):
        """Probe all registered engines for their capabilities"""
        print("🔍 Discovering engine capabilities...")
        
        async with aiohttp.ClientSession() as session:
            for engine_name, engine_info in self.engines.items():
                try:
                    # Probe with all known profiles instead of "*"
                    probe_data = {"probe": [
                        "zw/code.intent@^0", "zw/code.plan@^0", "zw/code.scaffold@^0",
                        "zw/code.impl@^0", "zw/code.test@^0", "zw/code.build@^0",
                        "zw/code.run@^0", "zw/code.diff@^0",
                        "zw/prosody@^0", "zw/sync@^0", "zw/voice@^0"
                    ]}
                    
                    async with session.post(
                        f"{engine_info['url']}/probe", 
                        json=probe_data,
                        timeout=5
                    ) as response:
                        if response.status == 200:
                            capabilities = await response.json()
                            engine_info["profiles"] = list(capabilities.get("supports", {}).keys())
                            engine_info["status"] = "online"
                            engine_info["engine_info"] = capabilities.get("engine", {})
                            print(f"✅ {engine_name}: {engine_info['profiles']}")
                        else:
                            engine_info["status"] = "error"
                            engine_info["profiles"] = []
                            
                except Exception as e:
                    engine_info["status"] = "offline"
                    engine_info["profiles"] = []
                    print(f"❌ {engine_name}: offline ({str(e)[:50]})")
    
    def route_profiles_to_engines(self, requested_profiles: List[str]) -> Dict[str, List[str]]:
        """Determine which engine should handle which profiles"""
        routing = {}
        unhandled = []
        
        for profile in requested_profiles:
            profile_base = profile.split('@')[0]  # Strip version
            assigned = False
            
            for engine_name, engine_info in self.engines.items():
                if engine_info.get("status") == "online" and profile_base in engine_info["profiles"]:
                    if engine_name not in routing:
                        routing[engine_name] = []
                    routing[engine_name].append(profile)
                    assigned = True
                    break
            
            if not assigned:
                unhandled.append(profile)
        
        return {
            "routing": routing,
            "unhandled": unhandled
        }
    
    def extract_domain_requests(self, zw_request: Dict[str, Any], routing: Dict[str, List[str]]) -> Dict[str, Dict]:
        """Split the ZW request into domain-specific sub-requests"""
        domain_requests = {}
        
        for engine_name, profiles in routing.items():
            # Create a sub-request for this engine
            sub_request = {
                "meta": zw_request.get("meta", {}),
                "profiles": profiles
            }
            
            # Route relevant sections based on engine type
            if engine_name == "code":
                for key in ["intent", "plan", "scaffold", "impl", "test", "run", "guard"]:
                    if key in zw_request:
                        sub_request[key] = zw_request[key]
                        
            elif engine_name == "tts":
                for key in ["intent", "prosody", "sync", "voice", "emotion"]:
                    if key in zw_request:
                        sub_request[key] = zw_request[key]
                # Special handling for prosody.plan
                if "prosody.plan" in zw_request:
                    sub_request["prosody"] = zw_request["prosody.plan"]
                    
            # Add any engine-specific sections
            for key, value in zw_request.items():
                if key.startswith(f"{engine_name}."):
                    sub_request[key] = value
            
            domain_requests[engine_name] = sub_request
            
        return domain_requests
    
    async def coordinate_engines(self, domain_requests: Dict[str, Dict]) -> Dict[str, Any]:
        """Send requests to engines and collect results"""
        results = {}
        errors = []
        
        async with aiohttp.ClientSession() as session:
            tasks = []
            
            for engine_name, sub_request in domain_requests.items():
                engine_url = self.engines[engine_name]["url"]
                task = self.call_engine(session, engine_name, engine_url, sub_request)
                tasks.append(task)
            
            # Execute all engine calls in parallel
            engine_results = await asyncio.gather(*tasks, return_exceptions=True)
            
            for i, (engine_name, result) in enumerate(zip(domain_requests.keys(), engine_results)):
                if isinstance(result, Exception):
                    errors.append(f"{engine_name}: {str(result)}")
                    results[engine_name] = {"error": str(result)}
                else:
                    results[engine_name] = result
        
        return {
            "results": results,
            "errors": errors
        }
    
    async def call_engine(self, session: aiohttp.ClientSession, engine_name: str, engine_url: str, sub_request: Dict) -> Dict:
        """Call a specific engine with its sub-request"""
        try:
            async with session.post(
                f"{engine_url}/render",
                json=sub_request,
                timeout=60
            ) as response:
                if response.status == 200:
                    return await response.json()
                else:
                    error_text = await response.text()
                    return {"error": f"HTTP {response.status}: {error_text}"}
                    
        except Exception as e:
            return {"error": str(e)}
    
    def create_unified_artifact(self, orchestration_id: str, engine_results: Dict[str, Any]) -> Path:
        """Combine all engine outputs into a single downloadable artifact"""
        artifact_dir = self.broker_root / f"orchestration_{orchestration_id}"
        artifact_dir.mkdir(exist_ok=True)
        
        # Create manifest
        manifest = {
            "orchestration_id": orchestration_id,
            "timestamp": time.time(),
            "engines": {},
            "artifacts": []
        }
        
        for engine_name, result in engine_results.items():
            if "error" in result:
                manifest["engines"][engine_name] = {"status": "error", "error": result["error"]}
                continue
                
            manifest["engines"][engine_name] = {"status": "success"}
            
            # Handle code engine artifacts
            if engine_name == "code" and "artifacts" in result:
                code_dir = artifact_dir / "code"
                code_dir.mkdir(exist_ok=True)
                
                # Try to download the code artifact
                project_id = result["artifacts"].get("project_id")
                if project_id:
                    try:
                        code_engine_url = self.engines["code"]["url"]
                        artifact_response = requests.get(f"{code_engine_url}/artifact/{project_id}")
                        if artifact_response.status_code == 200:
                            zip_path = code_dir / f"generated_code_{project_id}.zip"
                            with open(zip_path, 'wb') as f:
                                f.write(artifact_response.content)
                            manifest["artifacts"].append(f"code/generated_code_{project_id}.zip")
                    except Exception as e:
                        manifest["engines"][engine_name]["download_error"] = str(e)
            
            # Handle TTS engine artifacts
            if engine_name == "tts" and "audio" in result:
                audio_dir = artifact_dir / "audio"
                audio_dir.mkdir(exist_ok=True)
                
                # Save audio metadata and any generated files
                audio_manifest = audio_dir / "audio_manifest.json"
                with open(audio_manifest, 'w') as f:
                    json.dump(result["audio"], f, indent=2)
                manifest["artifacts"].append("audio/audio_manifest.json")
        
        # Save master manifest
        manifest_path = artifact_dir / "manifest.json"
        with open(manifest_path, 'w') as f:
            json.dump(manifest, f, indent=2)
        
        # Create README with instructions
        readme_content = f"""# ZW Orchestration Artifact

Generated by ZW Universal Broker
Orchestration ID: {orchestration_id}

## Contents

"""
        
        for artifact in manifest["artifacts"]:
            readme_content += f"- {artifact}\n"
            
        readme_content += f"""
## Engine Results

"""
        
        for engine_name, info in manifest["engines"].items():
            status = info["status"]
            readme_content += f"- **{engine_name}**: {status}\n"
            if status == "error":
                readme_content += f"  Error: {info.get('error', 'Unknown error')}\n"
        
        readme_path = artifact_dir / "README.md"
        with open(readme_path, 'w') as f:
            f.write(readme_content)
        
        # Create final zip
        zip_path = self.broker_root / f"orchestration_{orchestration_id}.zip"
        with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as zipf:
            for file_path in artifact_dir.rglob('*'):
                if file_path.is_file():
                    arcname = file_path.relative_to(artifact_dir)
                    zipf.write(file_path, arcname)
        
        return zip_path


# Create broker instance
broker = ZWBroker()

@app.route('/discover', methods=['POST'])
def discover():
    """Discover all available engines and their capabilities"""
    import asyncio
    
    # Run the async discovery in a new event loop
    try:
        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)
        loop.run_until_complete(broker.discover_engines())
        loop.close()
    except Exception as e:
        print(f"Discovery error: {e}")
    
    return jsonify({
        "broker": "ZW Universal Broker",
        "version": "0.1.0",
        "engines": broker.engines
    })

@app.route('/orchestrate', methods=['POST'])
def orchestrate():
    """Main orchestration endpoint - handles multi-domain ZW requests"""
    import asyncio
    
    zw_request = request.get_json()
    orchestration_id = str(uuid.uuid4())[:8]
    
    print(f"🎭 Starting orchestration {orchestration_id}")
    
    try:
        # Run async orchestration in event loop
        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)
        
        # Ensure engines are discovered
        loop.run_until_complete(broker.discover_engines())
        
        # Get requested profiles
        requested_profiles = zw_request.get("profiles", [])
        
        # Route profiles to engines
        routing_result = broker.route_profiles_to_engines(requested_profiles)
        routing = routing_result["routing"]
        unhandled = routing_result["unhandled"]
        
        print(f"📋 Routing: {routing}")
        if unhandled:
            print(f"⚠️  Unhandled profiles: {unhandled}")
        
        # Extract domain-specific requests
        domain_requests = broker.extract_domain_requests(zw_request, routing)
        
        # Coordinate engines
        coordination_result = loop.run_until_complete(broker.coordinate_engines(domain_requests))
        engine_results = coordination_result["results"]
        errors = coordination_result["errors"]
        
        # Create unified artifact
        artifact_path = broker.create_unified_artifact(orchestration_id, engine_results)
        
        loop.close()
        
        return jsonify({
            "orchestration_id": orchestration_id,
            "routing": routing,
            "unhandled_profiles": unhandled,
            "engine_results": {k: v for k, v in engine_results.items() if "error" not in v},
            "errors": errors,
            "artifact_ready": artifact_path.exists(),
            "download_url": f"/artifact/{orchestration_id}"
        })
        
    except Exception as e:
        print(f"Orchestration error: {e}")
        return jsonify({"error": str(e)}), 500

@app.route('/artifact/<orchestration_id>', methods=['GET'])
def get_orchestration_artifact(orchestration_id):
    """Download unified orchestration artifact"""
    zip_path = broker.broker_root / f"orchestration_{orchestration_id}.zip"
    
    if zip_path.exists():
        return send_file(zip_path, as_attachment=True)
    else:
        return jsonify({"error": "Orchestration artifact not found"}), 404

@app.route('/health', methods=['GET'])
def health():
    """Health check endpoint"""
    return jsonify({
        "status": "healthy",
        "broker": "ZW Universal Broker",
        "version": "0.1.0",
        "engines_registered": len(broker.engines)
    })


if __name__ == '__main__':
    print("🎭 ZW Universal Broker starting...")
    print("🌐 Orchestrating multiple AI domains through ZW protocol")
    print(f"📁 Artifacts: {broker.broker_root}")
    
    # Note: In production, use an async WSGI server like Hypercorn
    app.run(host='0.0.0.0', port=5010, debug=True)
