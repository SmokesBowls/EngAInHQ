#!/usr/bin/env python3
"""
MrLore - Literary Analysis Service
Clean Python implementation
"""

import json
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
import sys

class MrLoreHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            response = {
                "status": "healthy",
                "service": "mrlore", 
                "version": "2.0.0",
                "models_available": "ollama_available",
                "timestamp": time.time()
            }
            self.wfile.write(json.dumps(response).encode())
        else:
            self.send_error(404, "Endpoint not found")
    
    def log_message(self, format, *args):
        # Custom logging
        timestamp = time.strftime("[%Y-%m-%d %H:%M:%S]")
        print(f"{timestamp} MRLORE: {format % args}")

def main():
    PORT = 7006
    print(f"🧠 MrLore service starting on port {PORT}")
    print(f"🌐 Health check: http://localhost:{PORT}/health")
    
    try:
        server = HTTPServer(('', PORT), MrLoreHandler)
        print(f"✅ MrLore service started successfully")
        server.serve_forever()
    except Exception as e:
        print(f"❌ MrLore failed to start: {e}")
        sys.exit(1)

if __name__ == "__main__":
    main()
