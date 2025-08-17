#!/usr/bin/env bash
# EngAinHQ Beacon Discovery Service - beacon_discovery.sh
# Universal service discovery and coordination for AI ecosystem
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="beacon-discovery"
readonly DEFAULT_PORT=8080
readonly REGISTRY_FILE="${BEACON_REGISTRY:-$HOME/.engainhq/registry.json}"
readonly BEACON_DIR="$(dirname "$REGISTRY_FILE")"

# ======== CONFIGURATION ========
mkdir -p "$BEACON_DIR"

usage() {
cat <<EOF
🛰️  EngAinHQ Beacon Discovery Service v$VERSION
Universal service discovery for AI ecosystem

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  start [PORT]                - Start beacon discovery service (default: 8080)
  stop                        - Stop running beacon service
  register <name> <url>       - Register service with beacon
  unregister <name>           - Remove service from registry
  list                        - List all registered services
  find <name>                 - Find specific service
  health                      - Check beacon service health
  cleanup                     - Remove stale service entries

Options:
  --port <PORT>              - Specify beacon port (default: 8080)
  --registry <FILE>          - Use custom registry file
  --auto-cleanup             - Enable automatic stale service cleanup
  --cluster-mode             - Enable multi-beacon clustering
  --version                  - Show version information
  --help                     - Show this help

Registry Management:
  export                     - Export registry to JSON
  import <FILE>              - Import registry from JSON
  backup                     - Create registry backup
  restore <BACKUP>           - Restore from backup

Examples:
  $0 start                   # Start beacon on port 8080
  $0 register clutterbot http://localhost:8081
  $0 list                    # Show all services
  $0 find mrlore            # Find MrLore service
  $0 cleanup                # Remove dead services

Service Integration:
  # Services auto-register on startup
  clutterbot.sh --beacon 8081
  mrlore.sh --beacon 7006
  council.sh --beacon 8001

API Endpoints:
  GET  /                     - List all services
  POST /register             - Register new service
  POST /unregister          - Remove service
  GET  /health              - Beacon health check
  GET  /metrics             - System metrics
EOF
}

# ======== REGISTRY MANAGEMENT ========
init_registry() {
    if [ ! -f "$REGISTRY_FILE" ]; then
        echo '{}' > "$REGISTRY_FILE"
        log INFO "Initialized registry: $REGISTRY_FILE"
    fi
}

register_service() {
    local name="$1"
    local url="$2"
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    
    init_registry
    
    # Validate URL format
    if ! [[ "$url" =~ ^https?://[^[:space:]]+$ ]]; then
        die "Invalid URL format: $url"
    fi
    
    # Test service connectivity
    if command -v curl >/dev/null; then
        if ! curl -s --connect-timeout 3 "$url/health" >/dev/null 2>&1; then
            log WARN "Service health check failed: $url"
        fi
    fi
    
    # Update registry using jq if available, otherwise use manual JSON
    if command -v jq >/dev/null; then
        jq --arg name "$name" --arg url "$url" --arg ts "$timestamp" \
           '.[$name] = {"url": $url, "registered": $ts, "last_seen": $ts}' \
           "$REGISTRY_FILE" > "${REGISTRY_FILE}.tmp" && mv "${REGISTRY_FILE}.tmp" "$REGISTRY_FILE"
    else
        # Fallback manual JSON manipulation
        manual_json_update "$name" "$url" "$timestamp"
    fi
    
    log INFO "Registered service: $name -> $url"
    echo "✅ Registered: $name -> $url"
}

manual_json_update() {
    local name="$1"
    local url="$2"
    local timestamp="$3"
    
    # Simple JSON manipulation without jq
    local temp_file="${REGISTRY_FILE}.tmp"
    
    # Remove existing entry if present
    grep -v "\"$name\":" "$REGISTRY_FILE" > "$temp_file" 2>/dev/null || echo '{}' > "$temp_file"
    
    # Add new entry (simple approach)
    sed 's/}$//' "$temp_file" | sed '$s/$/,/' > "${temp_file}.2"
    echo "  \"$name\": {\"url\": \"$url\", \"registered\": \"$timestamp\", \"last_seen\": \"$timestamp\"}" >> "${temp_file}.2"
    echo "}" >> "${temp_file}.2"
    
    # Clean up empty commas and format
    sed 's/^,//' "${temp_file}.2" | sed 's/{,/{/' > "$REGISTRY_FILE"
    rm -f "$temp_file" "${temp_file}.2"
}

unregister_service() {
    local name="$1"
    
    init_registry
    
    if command -v jq >/dev/null; then
        jq --arg name "$name" 'del(.[$name])' "$REGISTRY_FILE" > "${REGISTRY_FILE}.tmp" && mv "${REGISTRY_FILE}.tmp" "$REGISTRY_FILE"
    else
        # Manual removal
        grep -v "\"$name\":" "$REGISTRY_FILE" > "${REGISTRY_FILE}.tmp" 2>/dev/null || echo '{}' > "${REGISTRY_FILE}.tmp"
        mv "${REGISTRY_FILE}.tmp" "$REGISTRY_FILE"
    fi
    
    log INFO "Unregistered service: $name"
    echo "❌ Unregistered: $name"
}

list_services() {
    init_registry
    
    echo "🛰️  Registered Services:"
    echo "===================="
    
    if command -v jq >/dev/null; then
        if [ "$(jq -r 'keys | length' "$REGISTRY_FILE")" -eq 0 ]; then
            echo "   No services registered"
            return
        fi
        
        jq -r 'to_entries[] | "\(.key) -> \(.value.url) [\(.value.last_seen)]"' "$REGISTRY_FILE" | \
        while read -r line; do
            echo "   📡 $line"
        done
    else
        # Fallback manual parsing
        if [ "$(wc -c < "$REGISTRY_FILE")" -le 3 ]; then
            echo "   No services registered"
            return
        fi
        
        grep -o '"[^"]*".*"http[^"]*"' "$REGISTRY_FILE" | while read -r line; do
            echo "   📡 $line"
        done
    fi
}

find_service() {
    local name="$1"
    
    init_registry
    
    if command -v jq >/dev/null; then
        local result
        result=$(jq -r --arg name "$name" '.[$name] // empty' "$REGISTRY_FILE")
        
        if [ -n "$result" ]; then
            echo "🎯 Found service: $name"
            echo "$result" | jq -r '"   URL: " + .url'
            echo "$result" | jq -r '"   Registered: " + .registered'
            echo "$result" | jq -r '"   Last Seen: " + .last_seen'
        else
            echo "❌ Service not found: $name"
            return 1
        fi
    else
        # Manual search
        if grep -q "\"$name\":" "$REGISTRY_FILE"; then
            echo "🎯 Found service: $name"
            grep "\"$name\":" "$REGISTRY_FILE"
        else
            echo "❌ Service not found: $name"
            return 1
        fi
    fi
}

cleanup_stale_services() {
    init_registry
    
    log INFO "Cleaning up stale services"
    local cleaned=0
    
    if command -v jq >/dev/null; then
        # Get all services and test their health
        jq -r 'to_entries[] | "\(.key) \(.value.url)"' "$REGISTRY_FILE" | while read -r name url; do
            if command -v curl >/dev/null; then
                if ! curl -s --connect-timeout 3 "$url/health" >/dev/null 2>&1; then
                    log INFO "Removing stale service: $name"
                    unregister_service "$name" >/dev/null
                    cleaned=$((cleaned + 1))
                fi
            fi
        done
    fi
    
    echo "🧹 Cleaned up $cleaned stale services"
}

# ======== BEACON SERVER ========
start_beacon_server() {
    local port="${1:-$DEFAULT_PORT}"
    
    # Check if already running
    if command -v netstat >/dev/null && netstat -ln 2>/dev/null | grep -q ":$port "; then
        die "Beacon already running on port $port"
    fi
    
    log INFO "Starting beacon discovery server on port $port"
    init_registry
    
    # Start Python HTTP server with embedded logic
    python3 -c "
import sys, json, time, http.server, socketserver, urllib.parse
from datetime import datetime, timezone

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else $port
REGISTRY_FILE = '$REGISTRY_FILE'

class BeaconHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/':
            self.handle_list_services()
        elif self.path == '/health':
            self.handle_health()
        elif self.path == '/metrics':
            self.handle_metrics()
        elif self.path.startswith('/find/'):
            service_name = self.path.split('/')[-1]
            self.handle_find_service(service_name)
        else:
            self.send_error(404)
    
    def do_POST(self):
        if self.path == '/register':
            self.handle_register()
        elif self.path == '/unregister':
            self.handle_unregister()
        else:
            self.send_error(404)
    
    def handle_list_services(self):
        try:
            with open(REGISTRY_FILE, 'r') as f:
                registry = json.load(f)
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.end_headers()
            
            # Add beacon info
            response = {
                'beacon': {
                    'version': '$VERSION',
                    'port': PORT,
                    'timestamp': datetime.now(timezone.utc).isoformat()
                },
                'services': registry
            }
            
            self.wfile.write(json.dumps(response, indent=2).encode())
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_register(self):
        try:
            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode('utf-8')
            
            # Parse form data or JSON
            if 'application/json' in self.headers.get('Content-Type', ''):
                data = json.loads(post_data)
                name = data.get('name')
                url = data.get('url')
            else:
                # Form data
                parsed = urllib.parse.parse_qs(post_data)
                name = parsed.get('name', [''])[0]
                url = parsed.get('url', [''])[0]
            
            if not name or not url:
                self.send_error(400, 'Missing name or url')
                return
            
            # Load existing registry
            try:
                with open(REGISTRY_FILE, 'r') as f:
                    registry = json.load(f)
            except:
                registry = {}
            
            # Add service
            timestamp = datetime.now(timezone.utc).isoformat()
            registry[name] = {
                'url': url,
                'registered': timestamp,
                'last_seen': timestamp
            }
            
            # Save registry
            with open(REGISTRY_FILE, 'w') as f:
                json.dump(registry, f, indent=2)
            
            self.send_response(201)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {'status': 'registered', 'name': name, 'url': url}
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_unregister(self):
        try:
            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode('utf-8')
            
            if 'application/json' in self.headers.get('Content-Type', ''):
                data = json.loads(post_data)
                name = data.get('name')
            else:
                parsed = urllib.parse.parse_qs(post_data)
                name = parsed.get('name', [''])[0]
            
            if not name:
                self.send_error(400, 'Missing name')
                return
            
            # Load and update registry
            try:
                with open(REGISTRY_FILE, 'r') as f:
                    registry = json.load(f)
            except:
                registry = {}
            
            if name in registry:
                del registry[name]
                
                with open(REGISTRY_FILE, 'w') as f:
                    json.dump(registry, f, indent=2)
                
                self.send_response(200)
                response = {'status': 'unregistered', 'name': name}
            else:
                self.send_response(404)
                response = {'status': 'not_found', 'name': name}
            
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_health(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'status': 'healthy',
            'service': 'beacon-discovery',
            'version': '$VERSION',
            'uptime': time.time(),
            'registry': REGISTRY_FILE
        }
        self.wfile.write(json.dumps(response).encode())
    
    def handle_metrics(self):
        try:
            with open(REGISTRY_FILE, 'r') as f:
                registry = json.load(f)
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {
                'total_services': len(registry),
                'services_list': list(registry.keys()),
                'registry_file': REGISTRY_FILE,
                'timestamp': datetime.now(timezone.utc).isoformat()
            }
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_find_service(self, name):
        try:
            with open(REGISTRY_FILE, 'r') as f:
                registry = json.load(f)
            
            if name in registry:
                self.send_response(200)
                response = {
                    'name': name,
                    'found': True,
                    'service': registry[name]
                }
            else:
                self.send_response(404)
                response = {
                    'name': name,
                    'found': False,
                    'error': 'Service not found'
                }
            
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def log_message(self, format, *args):
        # Custom logging
        timestamp = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
        print(f'[{timestamp}] BEACON: {format % args}')

# CORS preflight
class CORSHTTPRequestHandler(BeaconHandler):
    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type')
        self.end_headers()

print(f'🛰️  Starting EngAinHQ Beacon Discovery on port {PORT}')
print(f'📁 Registry: {REGISTRY_FILE}')
print(f'🌐 Web interface: http://localhost:{PORT}')
print(f'❌ Press Ctrl+C to stop')

with socketserver.TCPServer(('', PORT), CORSHTTPRequestHandler) as httpd:
    httpd.allow_reuse_address = True
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print(f'\\n🛑 Beacon discovery stopped')
        sys.exit(0)
" "$port" &
    
    local beacon_pid=$!
    echo "$beacon_pid" > "$BEACON_DIR/beacon.pid"
    
    echo "🛰️  Beacon Discovery started on port $port (PID: $beacon_pid)"
    echo "🌐 Web interface: http://localhost:$port"
    echo "📁 Registry: $REGISTRY_FILE"
    echo ""
    echo "API endpoints:"
    echo "   GET  http://localhost:$port/           - List services"
    echo "   POST http://localhost:$port/register   - Register service"
    echo "   GET  http://localhost:$port/health     - Health check"
    echo ""
    echo "❌ Use '$0 stop' to shutdown"
}

stop_beacon_server() {
    local pid_file="$BEACON_DIR/beacon.pid"
    
    if [ -f "$pid_file" ]; then
        local pid=$(cat "$pid_file")
        
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid"
            sleep 2
            
            # Force kill if still running
            if kill -0 "$pid" 2>/dev/null; then
                kill -9 "$pid"
                log WARN "Force killed beacon server"
            fi
            
            rm -f "$pid_file"
            echo "🛑 Beacon discovery server stopped"
        else
            rm -f "$pid_file"
            echo "ℹ️  Beacon server was not running"
        fi
    else
        echo "ℹ️  No beacon server PID file found"
    fi
}

check_beacon_health() {
    local port="${1:-$DEFAULT_PORT}"
    
    if command -v curl >/dev/null; then
        local response
        response=$(curl -s --connect-timeout 5 "http://localhost:$port/health" 2>/dev/null || echo "")
        
        if [ -n "$response" ]; then
            echo "✅ Beacon healthy on port $port"
            echo "$response" | python3 -m json.tool 2>/dev/null || echo "$response"
            return 0
        else
            echo "❌ Beacon not responding on port $port"
            return 1
        fi
    else
        echo "⚠️  curl not available for health check"
        
        # Check if process is running
        local pid_file="$BEACON_DIR/beacon.pid"
        if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
            echo "✅ Beacon process running"
            return 0
        else
            echo "❌ Beacon process not found"
            return 1
        fi
    fi
}

# ======== REGISTRY BACKUP/RESTORE ========
export_registry() {
    init_registry
    
    local export_file="${1:-$BEACON_DIR/registry_export_$(date +%Y%m%d_%H%M%S).json}"
    cp "$REGISTRY_FILE" "$export_file"
    echo "📤 Registry exported to: $export_file"
}

import_registry() {
    local import_file="$1"
    
    if [ ! -f "$import_file" ]; then
        die "Import file not found: $import_file"
    fi
    
    # Validate JSON
    if command -v python3 >/dev/null; then
        if ! python3 -m json.tool "$import_file" >/dev/null 2>&1; then
            die "Invalid JSON in import file: $import_file"
        fi
    fi
    
    # Backup current registry
    backup_registry >/dev/null
    
    cp "$import_file" "$REGISTRY_FILE"
    echo "📥 Registry imported from: $import_file"
}

backup_registry() {
    init_registry
    
    local backup_dir="$BEACON_DIR/backups"
    mkdir -p "$backup_dir"
    
    local backup_file="$backup_dir/registry_backup_$(date +%Y%m%d_%H%M%S).json"
    cp "$REGISTRY_FILE" "$backup_file"
    echo "💾 Registry backed up to: $backup_file"
}

restore_registry() {
    local backup_file="$1"
    
    if [ ! -f "$backup_file" ]; then
        die "Backup file not found: $backup_file"
    fi
    
    cp "$backup_file" "$REGISTRY_FILE"
    echo "♻️  Registry restored from: $backup_file"
}

# ======== LOGGING FUNCTIONS ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;  # Red
        WARN)  color='\033[1;33m' ;;  # Yellow
        INFO)  color='\033[0;36m' ;;  # Cyan
    esac
    
    printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$SERVICE_NAME" "$message" >&2
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        start)
            start_beacon_server "$@"
            ;;
        stop)
            stop_beacon_server
            ;;
        register)
            [ $# -lt 2 ] && die "Usage: $0 register <name> <url>"
            register_service "$1" "$2"
            ;;
        unregister)
            [ $# -lt 1 ] && die "Usage: $0 unregister <name>"
            unregister_service "$1"
            ;;
        list)
            list_services
            ;;
        find)
            [ $# -lt 1 ] && die "Usage: $0 find <name>"
            find_service "$1"
            ;;
        health)
            check_beacon_health "$@"
            ;;
        cleanup)
            cleanup_stale_services
            ;;
        export)
            export_registry "$@"
            ;;
        import)
            [ $# -lt 1 ] && die "Usage: $0 import <file>"
            import_registry "$1"
            ;;
        backup)
            backup_registry
            ;;
        restore)
            [ $# -lt 1 ] && die "Usage: $0 restore <backup_file>"
            restore_registry "$1"
            ;;
        --version|-v)
            echo "$SERVICE_NAME $VERSION"
            ;;
        --help|-h|"")
            usage
            ;;
        *)
            die "Unknown command: $cmd"
            ;;
    esac
}

# ======== EXECUTION ========
main "$@"