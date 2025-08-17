#!/usr/bin/env bash
# SpeakerAgent Industrial Communication System - speaker_agent.sh
# Intelligent status communication for AI processing workflows
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="speaker-agent"
readonly DEFAULT_PORT=8085
readonly SPEAKER_HOME="${SPEAKER_HOME:-$HOME/.engainhq/speaker}"
readonly MESSAGES_DIR="$SPEAKER_HOME/messages"
readonly QUEUE_FILE="$SPEAKER_HOME/message_queue.json"

# ======== MESSAGE PRIORITY SYSTEM ========
declare -A PRIORITY_MESSAGES=(
    [1]="System optimizing resources - responses momentarily|Performing deep cognitive processing|Running comprehensive analysis|Engaging advanced reasoning protocols"
    [2]="Council is deliberating - wisdom takes time|Synthesizing diverse perspectives|Specialist agents reviewing proposal|Cross-referencing knowledge domains"
    [3]="Processing your request with care|Considering all angles carefully|Analyzing patterns and relationships|Building comprehensive response"
    [4]="Your request is important to us|Working diligently on your inquiry|Preparing thoughtful analysis|Gathering relevant insights"
    [5]="Please wait while we process|System is working on your request|Analysis in progress|Generating response"
)

declare -A PRIORITY_COLORS=(
    [1]='\033[0;35m'  # Magenta - High priority
    [2]='\033[0;36m'  # Cyan - Council/multi-agent
    [3]='\033[0;33m'  # Yellow - Normal processing
    [4]='\033[0;32m'  # Green - Standard
    [5]='\033[0;37m'  # Gray - Low priority
)

# ======== CONFIGURATION ========
mkdir -p "$SPEAKER_HOME" "$MESSAGES_DIR"

usage() {
cat <<EOF
🔊 SpeakerAgent Industrial Communication System v$VERSION
Intelligent status updates for AI processing workflows

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  start [PORT]              - Start SpeakerAgent service (default: 8085)
  stop                      - Stop running service
  say <message> [priority]  - Broadcast message with priority (1-5)
  queue <message> [priority] - Add message to queue
  status                    - Show service status
  test                      - Test message system
  clear                     - Clear message queue

Service Management:
  daemon                    - Run as background daemon
  health                    - Check service health
  logs                      - Show recent message logs
  metrics                   - Show communication metrics

Message Management:
  messages list             - List recent messages
  messages clear            - Clear message history
  templates list            - Show message templates
  templates add <t> <m>  - Add custom template

Options:
  --port <PORT>            - Specify service port (default: 8085)
  --interval <SECONDS>     - Message display interval (default: 5-15s)
  --quiet                  - Suppress console output
  --persistent             - Keep messages visible longer
  --no-color               - Disable color output
  --format <text|json>     - Output format
  --beacon                 - Run as beacon microservice
  --version                - Show version information
  --help                   - Show this help

Priority Levels:
  1 - Critical system operations (magenta)
  2 - Multi-agent collaboration (cyan)
  3 - Standard processing (yellow) 
  4 - Routine operations (green)
  5 - Background tasks (gray)

Examples:
  $0 start                 # Start communication service
  $0 say "Council deliberating" 2
  $0 queue "Analysis complete" 1
  $0 daemon               # Run as background service

Integration:
  # Council of 5 integration
  council.sh consult "question" --speaker-agent

  # MrLore integration  
  mrlore.sh analyze file.txt --speaker-updates

  # Direct API calls
  curl -X POST localhost:8085/say -d '{"msg":"Processing...","pri":3}'
EOF
}

# ======== LOGGING SYSTEM ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_file="$SPEAKER_HOME/speaker.log"
    
    # Color coding for levels
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;
        WARN)  color='\033[1;33m' ;;
        INFO)  color='\033[0;36m' ;;
        DEBUG) color='\033[0;37m' ;;
    esac
    
    # Console output (if not quiet)
    if [ "${SPEAKER_QUIET:-false}" != "true" ]; then
        printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$SERVICE_NAME" "$message" >&2
    fi
    
    # Log file output
    printf "[%s] %s: %s\n" "$timestamp" "$SERVICE_NAME" "$message" >> "$log_file"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== MESSAGE QUEUE SYSTEM ========
init_queue() {
    if [ ! -f "$QUEUE_FILE" ]; then
        echo '{"messages": [], "stats": {"total_sent": 0, "last_message": ""}}' > "$QUEUE_FILE"
        log INFO "Initialized message queue: $QUEUE_FILE"
    fi
}

add_to_queue() {
    local message="$1"
    local priority="${2:-3}"
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    
    init_queue
    
    # Add message to queue using jq if available
    if command -v jq >/dev/null; then
        local temp_file=$(mktemp)
        jq --arg msg "$message" --arg pri "$priority" --arg ts "$timestamp" \
           '.messages += [{"message": $msg, "priority": ($pri|tonumber), "timestamp": $ts, "status": "queued"}]' \
           "$QUEUE_FILE" > "$temp_file" && mv "$temp_file" "$QUEUE_FILE"
    else
        # Fallback manual JSON handling
        manual_queue_add "$message" "$priority" "$timestamp"
    fi
    
    log INFO "Queued message (priority $priority): $message"
}

manual_queue_add() {
    local message="$1"
    local priority="$2"
    local timestamp="$3"
    
    # Simple JSON append (basic implementation)
    local temp_file=$(mktemp)
    
    # Read existing content
    if [ -s "$QUEUE_FILE" ]; then
        head -n -1 "$QUEUE_FILE" > "$temp_file"
        echo '  ,"messages": [' >> "$temp_file"
    else
        echo '{"messages": [' > "$temp_file"
    fi
    
    # Add new message
    cat >> "$temp_file" <<EOF
    {
      "message": "$message",
      "priority": $priority,
      "timestamp": "$timestamp",
      "status": "queued"
    }
  ],
  "stats": {"total_sent": 0, "last_message": ""}
}
EOF
    
    mv "$temp_file" "$QUEUE_FILE"
}

get_next_message() {
    local priority="${1:-3}"
    
    init_queue
    
    # Get message for priority level
    local priority_msgs="${PRIORITY_MESSAGES[$priority]:-}"
    if [ -n "$priority_msgs" ]; then
        # Split on pipe and pick random message
        local IFS='|'
        local msgs_array=($priority_msgs)
        local msg_count=${#msgs_array[@]}
        local random_index=$((RANDOM % msg_count))
        echo "${msgs_array[$random_index]}"
    else
        echo "Processing your request..."
    fi
}

# ======== MESSAGE DISPLAY SYSTEM ========
display_message() {
    local message="$1"
    local priority="${2:-3}"
    local color="${PRIORITY_COLORS[$priority]:-\033[0m}"
    
    # Format message with timestamp and priority
    local timestamp=$(date '+%H:%M:%S')
    local priority_indicator=""
    
    case "$priority" in
        1) priority_indicator="🔴" ;;
        2) priority_indicator="🔵" ;;
        3) priority_indicator="🟡" ;;
        4) priority_indicator="🟢" ;;
        5) priority_indicator="⚪" ;;
    esac
    
    # Display message
    if [ "${SPEAKER_NO_COLOR:-false}" != "true" ]; then
        printf "${color}%s [%s] %s\033[0m\n" "$priority_indicator" "$timestamp" "$message"
    else
        printf "%s [%s] %s\n" "$priority_indicator" "$timestamp" "$message"
    fi
    
    # Log message
    log INFO "Displayed (P$priority): $message"
    
    # Update stats
    update_message_stats "$message"
}

update_message_stats() {
    local message="$1"
    
    if command -v jq >/dev/null && [ -f "$QUEUE_FILE" ]; then
        local temp_file=$(mktemp)
        jq --arg msg "$message" \
           '.stats.total_sent = (.stats.total_sent // 0) + 1 | .stats.last_message = $msg | .stats.last_update = now' \
           "$QUEUE_FILE" > "$temp_file" && mv "$temp_file" "$QUEUE_FILE"
    fi
}

# ======== SERVICE MANAGEMENT ========
start_speaker_service() {
    local port="${1:-$DEFAULT_PORT}"
    
    log INFO "Starting SpeakerAgent service on port $port"
    
    # Check if already running
    if command -v netstat >/dev/null && netstat -ln 2>/dev/null | grep -q ":$port "; then
        die "SpeakerAgent already running on port $port"
    fi
    
    init_queue
    
    # Start embedded Python service
    python3 -c "
import sys, json, time, http.server, socketserver, threading, random
from urllib.parse import urlparse, parse_qs
from datetime import datetime

PORT = $port
SERVICE_NAME = 'speaker-agent'
QUEUE_FILE = '$QUEUE_FILE'

# Message templates by priority
PRIORITY_MESSAGES = {
    1: ['System optimizing resources - responses momentarily', 'Performing deep cognitive processing', 'Running comprehensive analysis'],
    2: ['Council is deliberating - wisdom takes time', 'Synthesizing diverse perspectives', 'Specialist agents reviewing proposal'],
    3: ['Processing your request with care', 'Considering all angles carefully', 'Analyzing patterns and relationships'],
    4: ['Your request is important to us', 'Working diligently on your inquiry', 'Preparing thoughtful analysis'],
    5: ['Please wait while we process', 'System is working on your request', 'Analysis in progress']
}

class SpeakerHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_health()
        elif self.path == '/status':
            self.send_status()
        elif self.path == '/messages':
            self.send_messages()
        elif self.path == '/metrics':
            self.send_metrics()
        else:
            self.send_info()
    
    def do_POST(self):
        if self.path == '/say':
            self.handle_say()
        elif self.path == '/queue':
            self.handle_queue()
        elif self.path == '/clear':
            self.handle_clear()
        else:
            self.send_error(404)
    
    def send_health(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'status': 'healthy',
            'service': SERVICE_NAME,
            'version': '$VERSION',
            'port': PORT,
            'timestamp': time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_status(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'service': SERVICE_NAME,
            'version': '$VERSION',
            'port': PORT,
            'capabilities': ['message_display', 'priority_queuing', 'ai_workflow_communication'],
            'priority_levels': 5,
            'uptime': time.time(),
            'message_templates': len(PRIORITY_MESSAGES),
            'timestamp': time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_messages(self):
        try:
            with open(QUEUE_FILE, 'r') as f:
                queue_data = json.load(f)
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps(queue_data).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def send_metrics(self):
        try:
            with open(QUEUE_FILE, 'r') as f:
                queue_data = json.load(f)
            
            stats = queue_data.get('stats', {})
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {
                'total_messages_sent': stats.get('total_sent', 0),
                'last_message': stats.get('last_message', ''),
                'last_update': stats.get('last_update', ''),
                'queue_length': len(queue_data.get('messages', [])),
                'service_uptime': time.time()
            }
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_say(self):
        try:
            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode('utf-8')
            
            if 'application/json' in self.headers.get('Content-Type', ''):
                data = json.loads(post_data)
                message = data.get('msg', data.get('message', ''))
                priority = int(data.get('pri', data.get('priority', 3)))
            else:
                # Form data
                parsed = dict(x.split('=') for x in post_data.split('&') if '=' in x)
                message = parsed.get('message', '')
                priority = int(parsed.get('priority', 3))
            
            if not message:
                self.send_error(400, 'Missing message')
                return
            
            # Display message immediately
            timestamp = datetime.now().strftime('%H:%M:%S')
            priority_indicators = {1: '🔴', 2: '🔵', 3: '🟡', 4: '🟢', 5: '⚪'}
            indicator = priority_indicators.get(priority, '⚪')
            
            print(f'{indicator} [{timestamp}] {message}')
            
            # Update stats
            try:
                with open(QUEUE_FILE, 'r') as f:
                    queue_data = json.load(f)
                
                stats = queue_data.get('stats', {})
                stats['total_sent'] = stats.get('total_sent', 0) + 1
                stats['last_message'] = message
                stats['last_update'] = time.time()
                queue_data['stats'] = stats
                
                with open(QUEUE_FILE, 'w') as f:
                    json.dump(queue_data, f, indent=2)
            except:
                pass
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {
                'status': 'displayed',
                'message': message,
                'priority': priority,
                'timestamp': time.time()
            }
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_queue(self):
        try:
            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode('utf-8')
            
            if 'application/json' in self.headers.get('Content-Type', ''):
                data = json.loads(post_data)
                message = data.get('msg', data.get('message', ''))
                priority = int(data.get('pri', data.get('priority', 3)))
            else:
                parsed = dict(x.split('=') for x in post_data.split('&') if '=' in x)
                message = parsed.get('message', '')
                priority = int(parsed.get('priority', 3))
            
            if not message:
                # Generate message from template
                messages = PRIORITY_MESSAGES.get(priority, ['Processing...'])
                message = random.choice(messages)
            
            # Add to queue
            try:
                with open(QUEUE_FILE, 'r') as f:
                    queue_data = json.load(f)
            except:
                queue_data = {'messages': [], 'stats': {}}
            
            queue_data['messages'].append({
                'message': message,
                'priority': priority,
                'timestamp': datetime.now().isoformat(),
                'status': 'queued'
            })
            
            with open(QUEUE_FILE, 'w') as f:
                json.dump(queue_data, f, indent=2)
            
            self.send_response(201)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {
                'status': 'queued',
                'message': message,
                'priority': priority
            }
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def handle_clear(self):
        try:
            # Clear message queue
            queue_data = {'messages': [], 'stats': {'total_sent': 0, 'last_message': ''}}
            with open(QUEUE_FILE, 'w') as f:
                json.dump(queue_data, f, indent=2)
            
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            
            response = {'status': 'cleared', 'timestamp': time.time()}
            self.wfile.write(json.dumps(response).encode())
            
        except Exception as e:
            self.send_error(500, str(e))
    
    def send_info(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'service': SERVICE_NAME,
            'message': 'SpeakerAgent Communication System',
            'version': '$VERSION',
            'documentation': 'AI workflow communication and status updates'
        }
        self.wfile.write(json.dumps(response).encode())
    
    def log_message(self, format, *args):
        if '$SPEAKER_QUIET' != 'true':
            timestamp = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
            print(f'[{timestamp}] SPEAKER: {format % args}')

print(f'🔊 SpeakerAgent starting on port {PORT}')
print(f'🌐 Health check: http://localhost:{PORT}/health')
print(f'📨 Message API: http://localhost:{PORT}/say')

with socketserver.TCPServer(('', PORT), SpeakerHandler) as httpd:
    httpd.allow_reuse_address = True
    
    # Register with beacon discovery
    try:
        import urllib.request
        data = json.dumps({'name': SERVICE_NAME, 'url': f'http://localhost:{PORT}'}).encode()
        req = urllib.request.Request('http://localhost:8080/register', data=data,
                                   headers={'Content-Type': 'application/json'})
        urllib.request.urlopen(req, timeout=3)
        print('✅ Registered with beacon discovery')
    except:
        print('⚠️  Could not register with beacon discovery')
    
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print(f'\\n🛑 SpeakerAgent service stopped')
        sys.exit(0)
" &
    
    local service_pid=$!
    echo "$service_pid" > "$SPEAKER_HOME/speaker.pid"
    
    echo "🔊 SpeakerAgent service started (PID: $service_pid)"
    echo "🌐 Service URL: http://localhost:$port"
    echo "📨 Message API: POST http://localhost:$port/say"
    echo ""
    echo "Test message: curl -X POST http://localhost:$port/say -d '{\"msg\":\"Test message\",\"pri\":2}' -H 'Content-Type: application/json'"
}

stop_speaker_service() {
    local pid_file="$SPEAKER_HOME/speaker.pid"
    
    if [ -f "$pid_file" ]; then
        local pid=$(cat "$pid_file")
        
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid"
            sleep 2
            
            if kill -0 "$pid" 2>/dev/null; then
                kill -9 "$pid"
                log WARN "Force killed SpeakerAgent service"
            fi
            
            rm -f "$pid_file"
            echo "🛑 SpeakerAgent service stopped"
        else
            rm -f "$pid_file"
            echo "ℹ️  SpeakerAgent service was not running"
        fi
    else
        echo "ℹ️  No SpeakerAgent PID file found"
    fi
}

# ======== MESSAGE INTERFACE ========
send_message() {
    local message="$1"
    local priority="${2:-3}"
    local port="${SPEAKER_PORT:-$DEFAULT_PORT}"
    
    # Try API first
    if command -v curl >/dev/null; then
        local response
        response=$(curl -s -X POST "http://localhost:$port/say" \
                      -H "Content-Type: application/json" \
                      -d "{\"msg\":\"$message\",\"pri\":$priority}" 2>/dev/null || echo "")
        
        if [ -n "$response" ]; then
            log INFO "Sent via API: $message"
            return 0
        fi
    fi
    
    # Fallback to local display
    display_message "$message" "$priority"
}

queue_message() {
    local message="$1"
    local priority="${2:-3}"
    
    if [ -z "$message" ]; then
        # Generate message from templates
        message=$(get_next_message "$priority")
    fi
    
    # Try API first
    if command -v curl >/dev/null; then
        local port="${SPEAKER_PORT:-$DEFAULT_PORT}"
        curl -s -X POST "http://localhost:$port/queue" \
             -H "Content-Type: application/json" \
             -d "{\"msg\":\"$message\",\"pri\":$priority}" >/dev/null 2>&1 && return 0
    fi
    
    # Fallback to local queue
    add_to_queue "$message" "$priority"
}

# ======== STATUS AND MONITORING ========
show_service_status() {
    echo "🔊 SpeakerAgent Service Status"
    echo "=============================="
    
    local pid_file="$SPEAKER_HOME/speaker.pid"
    local port="${SPEAKER_PORT:-$DEFAULT_PORT}"
    
    # Check if service is running
    if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
        local pid=$(cat "$pid_file")
        echo "   🟢 Service: Running (PID: $pid)"
        echo "   🌐 Port: $port"
        
        # Test API connectivity
        if command -v curl >/dev/null; then
            if curl -s --connect-timeout 3 "http://localhost:$port/health" >/dev/null; then
                echo "   ✅ API: Responding"
            else
                echo "   ⚠️  API: Not responding"
            fi
        fi
    else
        echo "   🔴 Service: Stopped"
    fi
    
    # Show queue status
    if [ -f "$QUEUE_FILE" ] && command -v jq >/dev/null; then
        local queue_length
        queue_length=$(jq -r '.messages | length' "$QUEUE_FILE" 2>/dev/null || echo "0")
        local total_sent
        total_sent=$(jq -r '.stats.total_sent // 0' "$QUEUE_FILE" 2>/dev/null || echo "0")
        
        echo "   📨 Messages queued: $queue_length"
        echo "   📊 Messages sent: $total_sent"
    fi
    
    # Show recent messages
    echo ""
    echo "📈 Recent Activity:"
    if [ -f "$SPEAKER_HOME/speaker.log" ]; then
        tail -3 "$SPEAKER_HOME/speaker.log" | while read -r line; do
            echo "   $line"
        done
    else
        echo "   No recent activity"
    fi
}

test_message_system() {
    echo "🧪 Testing SpeakerAgent Message System"
    echo "====================================="
    
    local test_messages=(
        "Testing priority 1 message"
        "Testing priority 2 message" 
        "Testing priority 3 message"
        "Testing priority 4 message"
        "Testing priority 5 message"
    )
    
    for i in {1..5}; do
        echo "Sending priority $i test message..."
        send_message "${test_messages[$((i-1))]}" "$i"
        sleep 2
    done
    
    echo ""
    echo "✅ Test sequence complete"
}

show_recent_logs() {
    echo "📜 SpeakerAgent Recent Logs"
    echo "=========================="
    
    if [ -f "$SPEAKER_HOME/speaker.log" ]; then
        tail -20 "$SPEAKER_HOME/speaker.log" | while read -r line; do
            echo "$line"
        done
    else
        echo "No log file found"
    fi
}

# ======== DAEMON MODE ========
run_as_daemon() {
    log INFO "Starting SpeakerAgent daemon mode"
    
    # Start service in background
    start_speaker_service "$DEFAULT_PORT" >/dev/null 2>&1 &
    
    # Wait a moment for startup
    sleep 3
    
    # Check if started successfully
    if [ -f "$SPEAKER_HOME/speaker.pid" ] && kill -0 "$(cat "$SPEAKER_HOME/speaker.pid")" 2>/dev/null; then
        echo "🔊 SpeakerAgent daemon started successfully"
        echo "   PID: $(cat "$SPEAKER_HOME/speaker.pid")"
        echo "   Port: $DEFAULT_PORT"
        echo "   Logs: $SPEAKER_HOME/speaker.log"
    else
        die "Failed to start SpeakerAgent daemon"
    fi
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        start)
            start_speaker_service "${1:-$DEFAULT_PORT}"
            ;;
        stop)
            stop_speaker_service
            ;;
        daemon)
            run_as_daemon
            ;;
        say)
            [ $# -eq 0 ] && die "Missing message argument"
            send_message "$1" "${2:-3}"
            ;;
        queue)
            queue_message "${1:-}" "${2:-3}"
            ;;
        test)
            test_message_system
            ;;
        status)
            show_service_status
            ;;
        health)
            if [ -f "$SPEAKER_HOME/speaker.pid" ] && kill -0 "$(cat "$SPEAKER_HOME/speaker.pid")" 2>/dev/null; then
                echo "✅ SpeakerAgent healthy"
                exit 0
            else
                echo "❌ SpeakerAgent not running"
                exit 1
            fi
            ;;
        logs)
            show_recent_logs
            ;;
        clear)
            init_queue
            echo '{"messages": [], "stats": {"total_sent": 0, "last_message": ""}}' > "$QUEUE_FILE"
            echo "🗑️  Message queue cleared"
            ;;
        messages)
            case "${1:-}" in
                list)
                    if [ -f "$QUEUE_FILE" ] && command -v jq >/dev/null; then
                        jq -r '.messages[]? | "\(.timestamp) [\(.priority)] \(.message)"' "$QUEUE_FILE"
                    else
                        echo "No messages found"
                    fi
                    ;;
                clear)
                    main clear
                    ;;
                *) echo "Message subcommands: list, clear" ;;
            esac
            ;;
        --beacon)
            start_speaker_service "$DEFAULT_PORT"
            ;;
        -v|--version)
            echo "$SERVICE_NAME $VERSION"
            ;;
        -h|--help|"")
            usage
            ;;
        *)
            die "Unknown command: $cmd"
            ;;
    esac
}

# ======== EXECUTION ========
main "$@"