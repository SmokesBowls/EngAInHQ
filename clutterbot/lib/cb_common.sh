#!/usr/bin/env bash
: "${SERVICE_NAME:=${CB_DEFAULT_SERVICE:-unknown}}" 

# ClutterBot Industrial Foundation - lib/cb_common.sh
# Industrial-grade common library for all ClutterBot components
set -euo pipefail

# ======== INDUSTRIAL CONSTANTS ========
readonly CB_VERSION="2.0.0"
readonly CB_NAMESPACE="clutterbot"
readonly CB_HOME="${CB_HOME:-$HOME/.clutterbot}"
readonly CB_CONFIG="${CB_CONFIG:-$CB_HOME/etc/cb.conf}"
readonly CB_LOG_DIR="${CB_LOG_DIR:-$CB_HOME/log}"
readonly CB_RUN_DIR="${CB_RUN_DIR:-$CB_HOME/run}"
readonly CB_DATA_DIR="${CB_DATA_DIR:-$CB_HOME/data}"

# ======== INITIALIZATION ========
init_clutterbot_env() {
    mkdir -p "$CB_HOME"/{bin,lib,etc,log,run,data}
    mkdir -p "$CB_DATA_DIR"/{workspace,sandbox,backups}
    
    # Initialize config if not exists
    if [ ! -f "$CB_CONFIG" ]; then
        cat > "$CB_CONFIG" <<EOF
# ClutterBot Configuration v$CB_VERSION
CB_DEFAULT_EDITOR="${EDITOR:-nano}"
CB_AUTO_BACKUP=true
CB_LOG_LEVEL=INFO
CB_BEACON_DISCOVERY=true
CB_WORKSPACE_AUTO_POPULATE=false
EOF
    fi
}

# ======== LOGGING SYSTEM ========
log() {
    local level="${1:-INFO}"
    local message="${2:-}"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local service="${SERVICE_NAME:-clutterbot}"
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;  # Red
        WARN)  color='\033[1;33m' ;;  # Yellow  
        INFO)  color='\033[0;36m' ;;  # Cyan
        DEBUG) color='\033[0;37m' ;;  # Gray
    esac
    
    # Console output with color
    printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$service" "$message" >&2
    
    # Log file output (no color)
    printf "[%s] %s: %s\n" "$timestamp" "$service" "$message" >> "$CB_LOG_DIR/$service.log"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== DRY RUN SYSTEM ========
run() {
    if [ "${CB_DRY_RUN:-false}" = "true" ]; then
        log INFO "DRY RUN: $*"
        return 0
    else
        log DEBUG "EXEC: $*"
        "$@"
    fi
}

# ======== CONFIGURATION CASCADE ========
load_config() {
    # Load system config if exists
    [ -f "$CB_CONFIG" ] && source "$CB_CONFIG"
    
    # Environment variables override config
    CB_EDITOR="${CB_EDITOR:-${CB_DEFAULT_EDITOR:-nano}}"
    CB_LOG_LEVEL="${CB_LOG_LEVEL:-INFO}"
}

# ======== SIGNAL HANDLING ========
setup_signal_handlers() {
    local service_name="${1:-$SERVICE_NAME}"
    
    cleanup_and_exit() {
        log INFO "Received shutdown signal, cleaning up..."
        
        # Kill beacon if running
        local pid_file="$CB_RUN_DIR/$service_name.pid"
        if [ -f "$pid_file" ]; then
            local pid=$(cat "$pid_file")
            if kill -0 "$pid" 2>/dev/null; then
                kill "$pid"
                log INFO "Stopped beacon process $pid"
            fi
            rm -f "$pid_file"
        fi
        
        log INFO "Service $service_name stopped gracefully"
        exit 0
    }
    
    trap cleanup_and_exit SIGTERM SIGINT
}

# ======== BEACON MICROSERVICE SYSTEM ========
start_beacon() {
    local service_name="${1:-$SERVICE_NAME}"
    local port="${2:-8080}"
    
    log INFO "Starting beacon for $service_name on port $port"
    
    # Check if port is already in use
    if command -v netstat >/dev/null && netstat -ln 2>/dev/null | grep -q ":$port "; then
        die "Port $port already in use"
    fi
    
    # Start embedded Python beacon server
    python3 - "$port" "$service_name" <<'PYTHON' &
import sys, json, time, http.server, socketserver
from urllib.parse import urlparse, parse_qs

PORT = int(sys.argv[1])
SERVICE = sys.argv[2]

class BeaconHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_health_response()
        elif self.path.startswith('/status'):
            self.send_status_response()
        else:
            self.send_service_info()
    
    def do_POST(self):
        if self.path == '/command':
            self.handle_command()
        else:
            self.send_error(404)
    
    def send_health_response(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        response = {"status": "healthy", "service": SERVICE, "timestamp": time.time()}
        self.wfile.write(json.dumps(response).encode())
    
    def send_status_response(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        response = {
            "service": SERVICE,
            "version": "2.0.0", 
            "uptime": time.time(),
            "capabilities": ["sandbox", "workspace", "ai-integration"]
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_service_info(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        response = {
            "service": SERVICE,
            "message": f"ClutterBot {SERVICE} service operational",
            "endpoints": ["/health", "/status", "/command"],
            "timestamp": time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def handle_command(self):
        # Future: Handle remote commands
        self.send_response(501)
        self.end_headers()
        self.wfile.write(b'{"error": "Command handling not implemented"}')
    
    def log_message(self, format, *args):
        pass  # Suppress HTTP request logging

with socketserver.TCPServer(("", PORT), BeaconHandler) as httpd:
    httpd.allow_reuse_address = True
    httpd.serve_forever()
PYTHON

    local beacon_pid=$!
    echo "$beacon_pid" > "$CB_RUN_DIR/$service_name.pid"
    log INFO "Beacon started: PID $beacon_pid, Port $port"
}

# ======== SERVICE HEALTH MONITORING ========
service_health() {
    local service_name="${1:-$SERVICE_NAME}"
    local pid_file="$CB_RUN_DIR/$service_name.pid"
    
    [ -f "$pid_file" ] || return 1
    local pid=$(cat "$pid_file")
    kill -0 "$pid" 2>/dev/null
}

# ======== UTILITY FUNCTIONS ========
detect_editor() {
    local editors=("${CB_EDITOR:-}" micro nano vim vi)
    
    for editor in "${editors[@]}"; do
        if [ -n "$editor" ] && command -v "$editor" >/dev/null 2>&1; then
            echo "$editor"
            return 0
        fi
    done
    
    echo "cat"  # Fallback for view-only
}

smart_backup() {
    local file="$1"
    local backup_dir="$CB_DATA_DIR/backups"
    local timestamp=$(date +%Y%m%d-%H%M%S)
    local backup_name="$(basename "$file").$timestamp"
    
    mkdir -p "$backup_dir"
    
    if [ -f "$file" ]; then
        run cp "$file" "$backup_dir/$backup_name"
        log INFO "Backed up: $file -> $backup_name"
        echo "$backup_dir/$backup_name"
    fi
}

# ======== FILE VALIDATION SYSTEM ========
validate_file() {
    local file="$1"
    local extension="${file##*.}"
    
    case "$extension" in
        sh|bash)
            if command -v shellcheck >/dev/null; then
                shellcheck "$file" && log INFO "✅ Shellcheck validation passed"
            else
                bash -n "$file" && log INFO "✅ Bash syntax validation passed"
            fi
            ;;
        py|python)
            python3 -m py_compile "$file" && log INFO "✅ Python syntax validation passed"
            ;;
        js)
            if command -v node >/dev/null; then
                node --check "$file" && log INFO "✅ JavaScript syntax validation passed"
            fi
            ;;
        *)
            log INFO "No validation available for .$extension files"
            return 0
            ;;
    esac
}

# ======== INITIALIZATION ON LOAD ========
# Auto-initialize environment when common library is sourced
if [ "${BASH_SOURCE[0]}" != "${0}" ]; then
    # Being sourced, not executed directly
    init_clutterbot_env
    load_config
    setup_signal_handlers
    
    # Set default SERVICE_NAME if not already set
    if [ -z "${SERVICE_NAME:-}" ]; then
        SERVICE_NAME="$(basename "${BASH_SOURCE[1]}" .sh 2>/dev/null || echo "clutterbot")"
    fi
fi
# --- ClutterBot compatibility stubs ---
set_terminal_theme() { :; }
setup_mood_profiles() { :; }
