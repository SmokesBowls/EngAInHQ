#!/usr/bin/env python3
from http.server import HTTPServer, BaseHTTPRequestHandler
import json
import time

services = {}

class BeaconHandler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path == '/register':
            try:
                content_length = int(self.headers.get('Content-Length', 0))
                data = json.loads(self.rfile.read(content_length).decode())
                services[data['name']] = data['url']
                self.send_response(200)
                self.send_header('Content-Type', 'application/json')
                self.end_headers()
                response = {"status": "registered", "name": data['name']}
                self.wfile.write(json.dumps(response).encode())
                print(f"✅ Registered: {data['name']} -> {data['url']}")
            except Exception as e:
                self.send_error(400, f"Registration failed: {e}")
        else:
            self.send_error(404)
        
    def do_GET(self):
        if self.path == '/services':
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps(services).encode())
        elif self.path == '/health':
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            response = {
                "status": "healthy", 
                "service": "beacon_discovery",
                "registered_services": len(services),
                "timestamp": time.time()
            }
            self.wfile.write(json.dumps(response).encode())
        else:
            self.send_error(404)
    
    def log_message(self, format, *args):
        timestamp = time.strftime('%Y-%m-%d %H:%M:%S')
        print(f'[{timestamp}] BEACON: {format % args}')

httpd = HTTPServer(('', 8081), BeaconHandler)
print(f"🔥 Beacon Discovery running on port 8081")
try:
    httpd.serve_forever()
except KeyboardInterrupt:
    print("\n🛑 Beacon Discovery stopped")
