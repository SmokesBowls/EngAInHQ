# Create a fresh working beacon:
cat > beacon_working.sh << 'SCRIPT_END'
#!/usr/bin/env bash
# Simple Working EngAinHQ Beacon
set -euo pipefail

start_beacon() {
    local port="${1:-8080}"
    echo "🛰️  Starting beacon on port $port..."
    
    python3 -c "
import json, http.server, socketserver
from datetime import datetime

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        if self.path == '/':
            response = {
                'service': 'EngAinHQ Beacon Discovery',
                'status': 'healthy', 
                'version': '2.0.0',
                'port': $port,
                'timestamp': datetime.now().isoformat()
            }
        elif self.path == '/health':
            response = {'status': 'healthy', 'service': 'beacon'}
        else:
            response = {'error': 'Not found'}
            
        self.wfile.write(json.dumps(response, indent=2).encode())

print('🛰️  Beacon running on port $port')
with socketserver.TCPServer(('', $port), Handler) as httpd:
    httpd.allow_reuse_address = True
    httpd.serve_forever()
" &
    
    echo "✅ Beacon started! Access: http://localhost:$port"
}

case "${1:-}" in
    start) start_beacon "${2:-8080}" ;;
    *) echo "Usage: $0 start [port]" ;;
esac
SCRIPT_END

# Make it executable:
chmod +x beacon_working.sh

# Test it:
./beacon_working.sh start
