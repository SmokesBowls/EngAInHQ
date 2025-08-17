#!/usr/bin/env python3
"""
MrLore Production Service - EngAInHQ Integration
Literary intelligence service with beacon integration and REST API

Port: 7006
Endpoints: /health, /analyze, /query, /status, /characters, /themes
"""

import os
import sys
import json
import argparse
import asyncio
import logging
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Any, Optional
import requests
import re
from dataclasses import dataclass, asdict

# FastAPI for REST API
try:
    from fastapi import FastAPI, HTTPException, BackgroundTasks
    from fastapi.responses import JSONResponse
    import uvicorn
except ImportError:
    print("❌ FastAPI not installed. Install with: pip install fastapi uvicorn")
    sys.exit(1)

# ======== CONFIGURATION ========
@dataclass
class MrLoreConfig:
    port: int = 7006
    host: str = "0.0.0.0"
    workspace_dir: str = "workspace"
    cache_dir: str = "cache"
    models_dir: str = "models"
    beacon_host: str = "localhost"
    beacon_port: int = 8080
    default_model: str = "qwen2:1.5b"
    chunk_size: int = 2000
    overlap: int = 200
    debug: bool = False

# ======== SERVICE REGISTRATION ========
class BeaconClient:
    def __init__(self, config: MrLoreConfig):
        self.config = config
        self.beacon_url = f"http://{config.beacon_host}:{config.beacon_port}"
        self.service_id = "mrlore"
        self.logger = logging.getLogger(__name__)
    
    async def register_service(self):
        """Register MrLore with beacon discovery"""
        registration_data = {
            "service_id": self.service_id,
            "name": "MrLore",
            "description": "Narrative intelligence and analysis service",
            "host": self.config.host,
            "port": self.config.port,
            "endpoints": [
                {"path": "/health", "method": "GET", "description": "Health check"},
                {"path": "/analyze", "method": "POST", "description": "Analyze text"},
                {"path": "/query", "method": "POST", "description": "Query analysis"},
                {"path": "/characters", "method": "GET", "description": "Get characters"},
                {"path": "/themes", "method": "GET", "description": "Get themes"},
                {"path": "/status", "method": "GET", "description": "Service status"}
            ],
            "capabilities": ["literary_analysis", "character_extraction", "theme_detection"],
            "version": "2.0.0",
            "started_at": datetime.now().isoformat()
        }
        
        try:
            response = requests.post(
                f"{self.beacon_url}/register", 
                json=registration_data,
                timeout=5
            )
            if response.status_code == 200:
                self.logger.info("Successfully registered with beacon discovery")
                return True
            else:
                self.logger.warning(f"Beacon registration failed: {response.status_code}")
                return False
        except Exception as e:
            self.logger.warning(f"Could not register with beacon: {e}")
            return False
    
    async def heartbeat(self):
        """Send periodic heartbeat to beacon"""
        while True:
            try:
                await asyncio.sleep(30)  # Heartbeat every 30 seconds
                response = requests.post(
                    f"{self.beacon_url}/heartbeat",
                    json={"service_id": self.service_id, "timestamp": datetime.now().isoformat()},
                    timeout=3
                )
            except Exception as e:
                self.logger.debug(f"Heartbeat failed: {e}")

# ======== CORE ANALYSIS ENGINE ========
class MrLoreEngine:
    """Core literary analysis engine - adapted from proven mobile version"""
    
    def __init__(self, config: MrLoreConfig):
        self.config = config
        self.workspace_dir = Path(config.workspace_dir)
        self.cache_dir = Path(config.cache_dir)
        self.memory_dir = self.cache_dir / "memory"
        self.ollama_url = "http://localhost:11434/api/generate"
        
        # Create directories
        self.workspace_dir.mkdir(exist_ok=True)
        self.cache_dir.mkdir(exist_ok=True)
        self.memory_dir.mkdir(exist_ok=True)
        
        # Memory databases
        self.character_memory = self.memory_dir / "characters.json"
        self.plot_memory = self.memory_dir / "plot_progression.json"
        self.themes_memory = self.memory_dir / "themes.json"
        self.chunk_index = self.memory_dir / "chunk_index.json"
        
        # Load existing memory
        self.character_data = self._load_json(self.character_memory, {})
        self.plot_data = self._load_json(self.plot_memory, [])
        self.themes_data = self._load_json(self.themes_memory, {})
        self.chunk_metadata = self._load_json(self.chunk_index, [])
        
        self.logger = logging.getLogger(__name__)
    
    def _load_json(self, filepath: Path, default):
        """Load JSON file or return default"""
        if filepath.exists():
            try:
                with open(filepath, 'r') as f:
                    return json.load(f)
            except Exception as e:
                self.logger.warning(f"Error loading {filepath}: {e}")
        return default
    
    def _save_json(self, filepath: Path, data):
        """Save data to JSON file"""
        try:
            with open(filepath, 'w') as f:
                json.dump(data, f, indent=2)
        except Exception as e:
            self.logger.error(f"Error saving {filepath}: {e}")
    
    async def analyze_text(self, text: str, title: str = "Unknown") -> Dict[str, Any]:
        """Analyze text and return structured results"""
        self.logger.info(f"Analyzing text: {title} ({len(text)} chars)")
        
        # Break into chunks
        chunks = self._chunk_text(text, title)
        
        results = {
            "title": title,
            "total_chunks": len(chunks),
            "characters": {},
            "themes": {},
            "plot_events": [],
            "analysis_timestamp": datetime.now().isoformat()
        }
        
        # Process each chunk
        for i, chunk in enumerate(chunks):
            try:
                chunk_analysis = await self._analyze_chunk(chunk)
                
                # Merge results
                if "characters" in chunk_analysis:
                    results["characters"].update(chunk_analysis["characters"])
                
                if "themes" in chunk_analysis:
                    results["themes"].update(chunk_analysis["themes"])
                
                if "plot_events" in chunk_analysis:
                    results["plot_events"].extend(chunk_analysis["plot_events"])
                
                self.logger.debug(f"Processed chunk {i+1}/{len(chunks)}")
                
            except Exception as e:
                self.logger.error(f"Error analyzing chunk {i}: {e}")
                continue
        
        # Update persistent memory
        self._update_memory(results, title)
        
        return results
    
    def _chunk_text(self, text: str, title: str) -> List[Dict[str, Any]]:
        """Split text into overlapping chunks"""
        words = text.split()
        chunks = []
        
        words_per_chunk = int(self.config.chunk_size * 0.75)
        overlap_words = int(self.config.overlap * 0.75)
        
        start_idx = 0
        chunk_num = 0
        
        while start_idx < len(words):
            end_idx = min(start_idx + words_per_chunk, len(words))
            chunk_words = words[start_idx:end_idx]
            chunk_text = ' '.join(chunk_words)
            
            chunks.append({
                "title": title,
                "chunk_id": f"{title}_chunk_{chunk_num:03d}",
                "start_word": start_idx,
                "end_word": end_idx,
                "text": chunk_text,
                "estimated_tokens": len(chunk_text) // 4
            })
            
            start_idx = max(start_idx + words_per_chunk - overlap_words, end_idx)
            chunk_num += 1
            
            if end_idx >= len(words):
                break
        
        return chunks
    
    async def _analyze_chunk(self, chunk: Dict[str, Any]) -> Dict[str, Any]:
        """Analyze a single chunk - adapted from mobile version"""
        try:
            prompt = f"""Read this story excerpt and identify:
1. Character names mentioned
2. Key events that happen
3. Important themes

TEXT:
{chunk['text'][:800]}

Response:"""

            response = await self._query_ollama(prompt)
            return self._parse_response(response, chunk["chunk_id"])
            
        except Exception as e:
            self.logger.error(f"Chunk analysis failed: {e}")
            return {"error": str(e)}
    
    async def _query_ollama(self, prompt: str, temperature: float = 0.3) -> str:
        """Query Ollama with async support"""
        try:
            payload = {
                "model": self.config.default_model,
                "prompt": prompt,
                "stream": False,
                "options": {
                    "temperature": temperature,
                    "num_predict": 500
                }
            }
            
            # Use asyncio to run the sync request
            loop = asyncio.get_event_loop()
            response = await loop.run_in_executor(
                None,
                lambda: requests.post(self.ollama_url, json=payload, timeout=60)
            )
            
            response.raise_for_status()
            result = response.json()
            return result.get("response", "").strip()
            
        except Exception as e:
            self.logger.error(f"Ollama query failed: {e}")
            return f"Error: {str(e)}"
    
    def _parse_response(self, response: str, chunk_id: str) -> Dict[str, Any]:
        """Parse LLM response into structured data"""
        characters = {}
        plot_events = []
        themes = {}
        
        try:
            # Extract capitalized words as potential character names
            words = response.split()
            for word in words:
                clean_word = re.sub(r'[^\w]', '', word)
                if (len(clean_word) > 2 and 
                    clean_word[0].isupper() and 
                    clean_word.isalpha() and
                    clean_word not in ['The', 'And', 'But', 'For', 'This', 'That']):
                    characters[clean_word] = f"Mentioned in {chunk_id}"
            
            # Extract sentences as plot events
            sentences = re.split(r'[.!?]+', response)
            for sentence in sentences:
                sentence = sentence.strip()
                if 10 < len(sentence) < 200:
                    plot_events.append(sentence)
            
            # Theme detection
            theme_keywords = ['power', 'love', 'war', 'peace', 'magic', 'destiny', 
                             'time', 'space', 'cosmic', 'ancient', 'hope', 'fear']
            
            response_lower = response.lower()
            for keyword in theme_keywords:
                if keyword in response_lower:
                    themes[keyword] = f"Present in {chunk_id}"
            
            return {
                "characters": characters,
                "plot_events": plot_events[:3],  # Limit to top 3
                "themes": themes
            }
            
        except Exception as e:
            self.logger.error(f"Response parsing failed: {e}")
            return {"error": str(e)}
    
    def _update_memory(self, analysis: Dict[str, Any], title: str):
        """Update persistent memory with new analysis"""
        try:
            # Update characters
            for name, info in analysis.get("characters", {}).items():
                if name not in self.character_data:
                    self.character_data[name] = {
                        "first_seen": title,
                        "developments": []
                    }
                
                self.character_data[name]["developments"].append({
                    "title": title,
                    "info": info,
                    "timestamp": datetime.now().isoformat()
                })
            
            # Update plot events
            for event in analysis.get("plot_events", []):
                self.plot_data.append(f"[{title}] {event}")
            
            # Update themes
            for theme, info in analysis.get("themes", {}).items():
                if theme not in self.themes_data:
                    self.themes_data[theme] = info
                else:
                    self.themes_data[theme] += f"; {info}"
            
            # Save to disk
            self._save_json(self.character_memory, self.character_data)
            self._save_json(self.plot_memory, self.plot_data)
            self._save_json(self.themes_memory, self.themes_data)
            
        except Exception as e:
            self.logger.error(f"Memory update failed: {e}")
    
    async def query_memory(self, question: str) -> str:
        """Query the accumulated memory"""
        try:
            # Build context from memory
            character_context = "\n".join([
                f"{name}: {data.get('developments', [])[-1] if data.get('developments') else 'No info'}"
                for name, data in list(self.character_data.items())[:10]
            ])
            
            plot_context = "\n".join(self.plot_data[-10:])  # Last 10 events
            
            theme_context = "\n".join([
                f"{theme}: {desc[:100]}"
                for theme, desc in list(self.themes_data.items())[:5]
            ])
            
            prompt = f"""You are MrLore, a literary analyst with comprehensive memory.

CHARACTERS:
{character_context}

RECENT PLOT EVENTS:
{plot_context}

THEMES:
{theme_context}

USER QUESTION: {question}

Answer based on the memory above:"""

            response = await self._query_ollama(prompt, temperature=0.7)
            return response
            
        except Exception as e:
            self.logger.error(f"Memory query failed: {e}")
            return f"Error querying memory: {str(e)}"
    
    def get_status(self) -> Dict[str, Any]:
        """Get current engine status"""
        return {
            "characters_tracked": len(self.character_data),
            "plot_events": len(self.plot_data),
            "themes_identified": len(self.themes_data),
            "chunks_processed": len(self.chunk_metadata),
            "model": self.config.default_model,
            "workspace": str(self.workspace_dir),
            "memory_size": sum([
                self.character_memory.stat().st_size if self.character_memory.exists() else 0,
                self.plot_memory.stat().st_size if self.plot_memory.exists() else 0,
                self.themes_memory.stat().st_size if self.themes_memory.exists() else 0
            ])
        }

# ======== REST API SERVICE ========
class MrLoreService:
    def __init__(self, config: MrLoreConfig):
        self.config = config
        self.engine = MrLoreEngine(config)
        self.beacon = BeaconClient(config)
        self.app = FastAPI(
            title="MrLore",
            description="Narrative Intelligence and Analysis Service",
            version="2.0.0"
        )
        self.logger = logging.getLogger(__name__)
        
        # Setup routes
        self._setup_routes()
    
    def _setup_routes(self):
        """Setup FastAPI routes"""
        
        @self.app.get("/health")
        async def health_check():
            """Health check endpoint"""
            return {"status": "healthy", "service": "mrlore", "timestamp": datetime.now().isoformat()}
        
        @self.app.get("/status")
        async def service_status():
            """Detailed service status"""
            try:
                engine_status = self.engine.get_status()
                return {
                    "service": "mrlore",
                    "version": "2.0.0",
                    "status": "operational",
                    "engine": engine_status,
                    "config": asdict(self.config),
                    "timestamp": datetime.now().isoformat()
                }
            except Exception as e:
                return {"status": "error", "error": str(e)}
        
        @self.app.post("/analyze")
        async def analyze_text(request: dict):
            """Analyze text content"""
            try:
                text = request.get("text", "")
                title = request.get("title", "Unknown")
                
                if not text:
                    raise HTTPException(status_code=400, detail="No text provided")
                
                result = await self.engine.analyze_text(text, title)
                return result
                
            except Exception as e:
                self.logger.error(f"Analysis failed: {e}")
                raise HTTPException(status_code=500, detail=str(e))
        
        @self.app.post("/query")
        async def query_analysis(request: dict):
            """Query the analysis memory"""
            try:
                question = request.get("question", "")
                
                if not question:
                    raise HTTPException(status_code=400, detail="No question provided")
                
                response = await self.engine.query_memory(question)
                return {"question": question, "answer": response, "timestamp": datetime.now().isoformat()}
                
            except Exception as e:
                self.logger.error(f"Query failed: {e}")
                raise HTTPException(status_code=500, detail=str(e))
        
        @self.app.get("/characters")
        async def get_characters():
            """Get all tracked characters"""
            return {
                "characters": self.engine.character_data,
                "count": len(self.engine.character_data),
                "timestamp": datetime.now().isoformat()
            }
        
        @self.app.get("/themes")
        async def get_themes():
            """Get all identified themes"""
            return {
                "themes": self.engine.themes_data,
                "count": len(self.engine.themes_data),
                "timestamp": datetime.now().isoformat()
            }
        
        @self.app.get("/plot")
        async def get_plot_events():
            """Get plot progression"""
            return {
                "events": self.plot_data[-50:],  # Last 50 events
                "total_count": len(self.engine.plot_data),
                "timestamp": datetime.now().isoformat()
            }
    
    async def start_service(self):
        """Start the service"""
        self.logger.info(f"Starting MrLore service on {self.config.host}:{self.config.port}")
        
        # Register with beacon discovery
        await self.beacon.register_service()
        
        # Start heartbeat task
        asyncio.create_task(self.beacon.heartbeat())
        
        # Start the API server
        config = uvicorn.Config(
            self.app,
            host=self.config.host,
            port=self.config.port,
            log_level="info" if self.config.debug else "warning"
        )
        
        server = uvicorn.Server(config)
        await server.serve()

# ======== MAIN CLI ========
def main():
    parser = argparse.ArgumentParser(description="MrLore Production Service")
    parser.add_argument("--daemon", action="store_true", help="Run as daemon service")
    parser.add_argument("--port", type=int, default=7006, help="Service port")
    parser.add_argument("--host", default="0.0.0.0", help="Service host")
    parser.add_argument("--debug", action="store_true", help="Enable debug logging")
    parser.add_argument("--model", default="qwen2:1.5b", help="Default Ollama model")
    parser.add_argument("--workspace", default="workspace", help="Workspace directory")
    
    args = parser.parse_args()
    
    # Setup logging
    log_level = logging.DEBUG if args.debug else logging.INFO
    logging.basicConfig(
        level=log_level,
        format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
    )
    
    logger = logging.getLogger(__name__)
    
    # Create configuration
    config = MrLoreConfig(
        port=args.port,
        host=args.host,
        workspace_dir=args.workspace,
        default_model=args.model,
        debug=args.debug
    )
    
    if args.daemon:
        logger.info("Starting MrLore in daemon mode")
        
        # Create and start service
        service = MrLoreService(config)
        
        try:
            asyncio.run(service.start_service())
        except KeyboardInterrupt:
            logger.info("Service interrupted by user")
        except Exception as e:
            logger.error(f"Service failed: {e}")
            sys.exit(1)
    else:
        # Interactive mode
        print("🧠 MrLore Production Service")
        print(f"Configuration: {config}")
        print("Use --daemon to run as service")

if __name__ == "__main__":
    main()
