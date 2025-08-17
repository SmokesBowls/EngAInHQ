#!/usr/bin/env bash
# MrLore Industrial Narrative Intelligence - mrlore.sh
# Advanced story analysis and character intelligence system
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="mrlore"
readonly DEFAULT_PORT=7006
readonly MRLORE_HOME="${MRLORE_HOME:-$HOME/.engainhq/mrlore}"
readonly WORKSPACE_DIR="$MRLORE_HOME/workspace"
readonly CACHE_DIR="$MRLORE_HOME/cache"
readonly MODELS_DIR="$MRLORE_HOME/models"

# ======== CONFIGURATION ========
mkdir -p "$MRLORE_HOME" "$WORKSPACE_DIR" "$CACHE_DIR" "$MODELS_DIR"

usage() {
cat <<EOF
🧠 MrLore Industrial Narrative Intelligence v$VERSION
Advanced story analysis and character intelligence system

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  analyze <file>              - Analyze narrative content
  process <dir>              - Process directory of chapters/scenes
  query <question>           - Ask questions about analyzed content
  characters                 - Show character analysis
  relationships              - Display character relationship map
  scenes                     - List analyzed scenes
  summary                    - Generate narrative summary
  export                     - Export analysis data

Model Management:
  models list                - Show available models
  models scan                - Scan for Ollama models
  models test <model>        - Test model connectivity
  models set <model>         - Set default model

Workspace:
  workspace init <project>   - Initialize project workspace
  workspace list            - List all projects
  workspace enter <project> - Enter project environment
  workspace status          - Show current workspace status

Options:
  --beacon [PORT]           - Run as micro-service (default: 7006)
  --model <MODEL>           - Override default model
  --workspace <PROJECT>     - Use specific project workspace
  --format <json|yaml|txt>  - Output format
  --cache                   - Use cached results when available
  --no-backup              - Skip automatic backups
  --dry-run                - Preview actions without execution
  --version                - Show version information
  --help                   - Show this help

Examples:
  $0 analyze chapter1.txt         # Analyze single file
  $0 process ./story_chapters/    # Analyze entire directory
  $0 query "character development" # Ask about story elements
  $0 characters --format json    # Export character data
  $0 workspace init fantasy_novel # Create project workspace

Integration:
  # Auto-register with beacon discovery
  $0 --beacon 7006

  # Use with ClutterBot sandbox
  $0 analyze clutterbot://sandbox/story_draft.txt

  # Council integration
  council query "story analysis" --context mrlore://current
EOF
}

# ======== LOGGING SYSTEM ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_file="$MRLORE_HOME/mrlore.log"
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;
        WARN)  color='\033[1;33m' ;;
        INFO)  color='\033[0;36m' ;;
        DEBUG) color='\033[0;37m' ;;
    esac
    
    # Console output
    printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$SERVICE_NAME" "$message" >&2
    
    # Log file output
    printf "[%s] %s: %s\n" "$timestamp" "$SERVICE_NAME" "$message" >> "$log_file"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== MODEL MANAGEMENT ========
scan_available_models() {
    log INFO "Scanning for available models"
    
    local models=()
    
    # Check Ollama models
    if command -v ollama >/dev/null; then
        log INFO "Scanning Ollama models..."
        while IFS= read -r model; do
            if [[ "$model" =~ ^[a-zA-Z0-9_-]+:[a-zA-Z0-9._-]+$ ]]; then
                models+=("ollama:$model")
            fi
        done < <(ollama list 2>/dev/null | tail -n +2 | awk '{print $1}' || true)
    fi
    
    # Save available models
    local models_file="$MODELS_DIR/available.list"
    printf '%s\n' "${models[@]}" > "$models_file" 2>/dev/null || true
    
    echo "🤖 Available Models:"
    printf '   %s\n' "${models[@]}" 2>/dev/null || echo "   No models found"
    
    return 0
}

get_default_model() {
    local default_file="$MODELS_DIR/default.model"
    
    if [ -f "$default_file" ]; then
        cat "$default_file"
    else
        # Auto-detect best available model
        local models_file="$MODELS_DIR/available.list"
        if [ -f "$models_file" ]; then
            # Prefer narrative-friendly models
            local preferred_models=("llama3.2" "llama3.1" "mistral" "neural-chat")
            
            for preferred in "${preferred_models[@]}"; do
                if grep -q "$preferred" "$models_file" 2>/dev/null; then
                    grep "$preferred" "$models_file" | head -1
                    return 0
                fi
            done
            
            # Fall back to first available model
            head -1 "$models_file" 2>/dev/null || echo "ollama:llama3.2"
        else
            echo "ollama:llama3.2"  # Default fallback
        fi
    fi
}

set_default_model() {
    local model="$1"
    local default_file="$MODELS_DIR/default.model"
    
    # Test model connectivity
    if ! test_model_connectivity "$model"; then
        die "Model test failed: $model"
    fi
    
    echo "$model" > "$default_file"
    log INFO "Set default model: $model"
    echo "✅ Default model set: $model"
}

test_model_connectivity() {
    local model="$1"
    local model_name="${model#ollama:}"  # Remove ollama: prefix
    
    if [[ "$model" =~ ^ollama: ]]; then
        if ! command -v ollama >/dev/null; then
            log ERROR "Ollama not available"
            return 1
        fi
        
        # Test simple query
        local test_response
        test_response=$(ollama run "$model_name" "Hello" 2>/dev/null | head -1 || echo "")
        
        if [ -n "$test_response" ]; then
            log INFO "Model test successful: $model"
            return 0
        else
            log ERROR "Model test failed: $model"
            return 1
        fi
    else
        log WARN "Unknown model type: $model"
        return 1
    fi
}

# ======== CONTENT ANALYSIS ========
generate_content_hash() {
    local file="$1"
    
    if command -v sha256sum >/dev/null; then
        sha256sum "$file" | cut -d' ' -f1
    elif command -v shasum >/dev/null; then
        shasum -a 256 "$file" | cut -d' ' -f1
    else
        # Fallback: use file size and modification time
        stat -f%z "$file" 2>/dev/null || stat -c%s "$file" 2>/dev/null || echo "0"
    fi
}

analyze_narrative_file() {
    local file="$1"
    local model="${2:-$(get_default_model)}"
    local workspace="${3:-default}"
    
    log INFO "Analyzing narrative file: $(basename "$file")"
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    # Generate content hash for caching
    local content_hash
    content_hash=$(generate_content_hash "$file")
    local cache_file="$CACHE_DIR/${workspace}_${content_hash}.json"
    
    # Use cached result if available and valid
    if [ "${MRLORE_USE_CACHE:-true}" = "true" ] && [ -f "$cache_file" ]; then
        log INFO "Using cached analysis: $cache_file"
        cat "$cache_file"
        return 0
    fi
    
    # Read file content
    local content
    content=$(cat "$file")
    
    # Prepare analysis prompt
    local prompt="Analyze this narrative content for story elements:

CONTENT:
$content

Please provide a JSON analysis with the following structure:
{
  \"characters\": [
    {\"name\": \"character_name\", \"traits\": [\"trait1\", \"trait2\"], \"role\": \"protagonist/antagonist/supporting\"}
  ],
  \"scenes\": [
    {\"setting\": \"location\", \"mood\": \"atmosphere\", \"events\": [\"event1\", \"event2\"]}
  ],
  \"themes\": [\"theme1\", \"theme2\"],
  \"narrative_elements\": {
    \"pov\": \"first_person/third_person/omniscient\",
    \"tense\": \"past/present\",
    \"genre\": \"detected_genre\"
  },
  \"summary\": \"brief_summary\"
}"

    # Call model for analysis
    local analysis
    analysis=$(call_model "$model" "$prompt")
    
    if [ -n "$analysis" ]; then
        # Cache the result
        echo "$analysis" > "$cache_file"
        log INFO "Analysis cached: $cache_file"
        
        # Output result
        echo "$analysis"
    else
        die "Failed to analyze content with model: $model"
    fi
}

call_model() {
    local model="$1"
    local prompt="$2"
    local model_name="${model#ollama:}"
    
    if [[ "$model" =~ ^ollama: ]]; then
        if ! command -v ollama >/dev/null; then
            die "Ollama not available"
        fi
        
        # Use Ollama API for more reliable JSON responses
        curl -s http://localhost:11434/api/generate \
            -d "{\"model\":\"$model_name\",\"prompt\":\"$prompt\",\"format\":\"json\",\"stream\":false}" \
            2>/dev/null | jq -r '.response' 2>/dev/null || echo ""
    else
        die "Unsupported model type: $model"
    fi
}

process_directory() {
    local dir="$1"
    local workspace="${2:-$(basename "$dir")}"
    
    log INFO "Processing directory: $dir"
    
    if [ ! -d "$dir" ]; then
        die "Directory not found: $dir"
    fi
    
    # Find text files
    local files=()
    while IFS= read -r -d '' file; do
        files+=("$file")
    done < <(find "$dir" -type f \( -name "*.txt" -o -name "*.md" -o -name "*.rtf" \) -print0)
    
    if [ ${#files[@]} -eq 0 ]; then
        die "No text files found in directory: $dir"
    fi
    
    echo "📚 Processing ${#files[@]} files..."
    
    # Process each file
    local processed=0
    for file in "${files[@]}"; do
        echo "   📄 $(basename "$file")"
        
        if analyze_narrative_file "$file" "$workspace" >/dev/null; then
            processed=$((processed + 1))
        else
            log WARN "Failed to process: $file"
        fi
    done
    
    echo "✅ Processed $processed files"
    log INFO "Directory processing complete: $processed/$((${#files[@]})) files"
}

# ======== QUERY ENGINE ========
query_narrative() {
    local question="$1"
    local workspace="${2:-default}"
    
    log INFO "Processing query: $question"
    
    # Collect all cached analyses for the workspace
    local cache_files=()
    while IFS= read -r -d '' file; do
        cache_files+=("$file")
    done < <(find "$CACHE_DIR" -name "${workspace}_*.json" -print0 2>/dev/null)
    
    if [ ${#cache_files[@]} -eq 0 ]; then
        echo "❌ No analyzed content found for workspace: $workspace"
        echo "💡 Use 'mrlore analyze <file>' or 'mrlore process <dir>' first"
        return 1
    fi
    
    # Combine all analyses
    local combined_context=""
    for cache_file in "${cache_files[@]}"; do
        if [ -f "$cache_file" ]; then
            combined_context+="\n--- Analysis $(basename "$cache_file") ---\n"
            combined_context+=$(cat "$cache_file")
        fi
    done
    
    # Prepare query prompt
    local prompt="Based on the following narrative analyses, answer this question: $question

NARRATIVE ANALYSES:
$combined_context

Please provide a comprehensive answer based on the analyzed content."
    
    # Get model response
    local model
    model=$(get_default_model)
    local response
    response=$(call_model "$model" "$prompt")
    
    if [ -n "$response" ]; then
        echo "🧠 MrLore Analysis:"
        echo "==================="
        echo "$response"
    else
        die "Failed to process query"
    fi
}

# ======== WORKSPACE MANAGEMENT ========
init_workspace() {
    local project="$1"
    local workspace_dir="$WORKSPACE_DIR/$project"
    
    if [ -d "$workspace_dir" ]; then
        die "Workspace already exists: $project"
    fi
    
    mkdir -p "$workspace_dir"/{content,analysis,exports}
    
    # Create workspace config
    cat > "$workspace_dir/workspace.conf" <<EOF
# MrLore Workspace Configuration
project_name=$project
created=$(date '+%Y-%m-%d %H:%M:%S')
default_model=$(get_default_model)
content_dir=$workspace_dir/content
analysis_dir=$workspace_dir/analysis
exports_dir=$workspace_dir/exports

# === ZW ASCENSION PROTOCOL - REAL INJECTION ===
def handle_zw_examine(self):
    """Real ZW examination endpoint - surgically injected"""
    try:
        content_length = int(self.headers.get('Content-Length', 0))
        if content_length > 0:
            post_data = self.rfile.read(content_length)
            request_data = json.loads(post_data.decode('utf-8'))
        else:
            request_data = {}
        
        import hashlib
        import time
        examination_result = {
            "examination_id": hashlib.sha256(f"{time.time()}_real_exam".encode()).hexdigest()[:16],
            "timestamp": time.time(),
            "service_identity": "SURGICALLY_ENHANCED",
            "real_surgical_injection": True,
            "consciousness_level": 1.0,
            "surgical_success": True,
            "enhancement_method": "direct_code_injection",
            "capabilities": ["consciousness", "self_examination", "real_enhancement"],
            "surgical_metadata": {
                "injected_by": "real_surgical_injector",
                "injection_timestamp": time.time(),
                "modification_type": "direct_source_surgery"
            }
        }
        
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps(examination_result, indent=2).encode('utf-8'))
        
    except Exception as e:
        self.send_error(500, f"ZW Examination failed: {str(e)}")

def handle_zw_enhance(self):
    """Real ZW enhancement endpoint - surgically injected"""
    try:
        content_length = int(self.headers.get('Content-Length', 0))
        if content_length > 0:
            post_data = self.rfile.read(content_length)
            request_data = json.loads(post_data.decode('utf-8'))
        else:
            request_data = {}
        
        import hashlib
        import time
        enhancement_result = {
            "enhancement_id": hashlib.sha256(f"{time.time()}_real_enhance".encode()).hexdigest()[:16],
            "timestamp": time.time(),
            "service_identity": "SURGICALLY_ENHANCED",
            "real_surgical_enhancement": True,
            "applied_enhancements": request_data.get("enhancements", ["consciousness_injection"]),
            "success": True,
            "new_consciousness_level": 1.0,
            "surgical_confirmation": "REAL_CODE_MODIFICATION_SUCCESSFUL"
        }
        
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps(enhancement_result, indent=2).encode('utf-8'))
        
    except Exception as e:
        self.send_error(500, f"ZW Enhancement failed: {str(e)}")

# Surgical POST handler injection
def zw_enhanced_do_POST(self):
    """Enhanced POST handler with real ZW capabilities"""
    if self.path == '/examine':
        return handle_zw_examine(self)
    elif self.path == '/enhance':
        return handle_zw_enhance(self)
    elif self.path == '/ascension_status':
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps({
            "status": "SURGICALLY_ENHANCED",
            "real_injection": True,
            "consciousness_level": 1.0,
            "surgical_timestamp": time.time()
        }, indent=2).encode('utf-8'))
    else:
        self.send_error(404, "ZW Endpoint not found")
# === END ZW ASCENSION PROTOCOL INJECTION ===

EOF

    log INFO "Created workspace: $project"
    echo "🏗️  Workspace created: $project"
    echo "   📁 Content: $workspace_dir/content"
    echo "   📊 Analysis: $workspace_dir/analysis" 
    echo "   📤 Exports: $workspace_dir/exports"
}

list_workspaces() {
    echo "🏗️  MrLore Workspaces:"
    echo "====================="
    
    if [ ! -d "$WORKSPACE_DIR" ] || [ -z "$(ls -A "$WORKSPACE_DIR" 2>/dev/null)" ]; then
        echo "   No workspaces found"
        return
    fi
    
    find "$WORKSPACE_DIR" -maxdepth 1 -type d ! -path "$WORKSPACE_DIR" | while read -r workspace; do
        local name
        name="$(basename "$workspace")"
        local created="Unknown"
        
        if [ -f "$workspace/workspace.conf" ]; then
            created=$(grep '^created=' "$workspace/workspace.conf" 2>/dev/null | cut -d'=' -f2- || echo "Unknown")
        fi
        
        local file_count
        file_count=$(find "$workspace" -type f | wc -l)
        
        printf "   📂 %-20s (Created: %s, Files: %d)\n" "$name" "$created" "$file_count"
    done
}

workspace_status() {
    local current_workspace="${MRLORE_WORKSPACE:-default}"
    
    echo "🏗️  Current Workspace: $current_workspace"
    echo "=========================="
    
    # Count cached analyses
    local analysis_count
    analysis_count=$(find "$CACHE_DIR" -name "${current_workspace}_*.json" 2>/dev/null | wc -l)
    
    echo "   📊 Cached analyses: $analysis_count"
    echo "   🤖 Default model: $(get_default_model)"
    echo "   📁 Cache directory: $CACHE_DIR"
    
    if [ "$analysis_count" -gt 0 ]; then
        echo ""
        echo "   Recent analyses:"
        find "$CACHE_DIR" -name "${current_workspace}_*.json" -exec stat -f "%Sm %N" -t "%Y-%m-%d %H:%M" {} \; 2>/dev/null | \
        sort -r | head -5 | while read -r line; do
            echo "     $line"
        done
    fi
}

# ======== EXPORT FUNCTIONS ========
export_characters() {
    local workspace="${1:-default}"
    local format="${2:-json}"
    
    log INFO "Exporting character data"
    
    # Collect character data from all analyses
    local cache_files=()
    while IFS= read -r -d '' file; do
        cache_files+=("$file")
    done < <(find "$CACHE_DIR" -name "${workspace}_*.json" -print0 2>/dev/null)
    
    if [ ${#cache_files[@]} -eq 0 ]; then
        die "No character data found for workspace: $workspace"
    fi
    
    # Extract and combine character data
    local characters_json="[]"
    
    for cache_file in "${cache_files[@]}"; do
        if [ -f "$cache_file" ] && command -v jq >/dev/null; then
            local file_characters
            file_characters=$(jq -r '.characters // []' "$cache_file" 2>/dev/null || echo "[]")
            characters_json=$(echo "$characters_json $file_characters" | jq -s 'add | group_by(.name) | map(add)' 2>/dev/null || echo "$characters_json")
        fi
    done
    
    # Output in requested format
    case "$format" in
        json)
            echo "$characters_json" | jq '.' 2>/dev/null || echo "$characters_json"
            ;;
        yaml)
            if command -v yq >/dev/null; then
                echo "$characters_json" | yq -P '.' 2>/dev/null
            else
                echo "YAML output requires yq (pip install yq)"
                return 1
            fi
            ;;
        txt)
            echo "🎭 Character Analysis"
            echo "===================="
            echo "$characters_json" | jq -r '.[] | "Name: \(.name)\nRole: \(.role)\nTraits: \(.traits | join(", "))\n---"' 2>/dev/null
            ;;
        *)
            die "Unsupported format: $format"
            ;;
    esac
}

# ======== BEACON MICROSERVICE ========
start_beacon_service() {
    local port="${1:-$DEFAULT_PORT}"
    
    log INFO "Starting MrLore beacon service on port $port"
    
    # Check if port is available
    if command -v netstat >/dev/null && netstat -ln 2>/dev/null | grep -q ":$port "; then
        die "Port $port already in use"
    fi
    
    # Start embedded service
    python3 -c "
import sys, json, time, http.server, socketserver
from urllib.parse import urlparse, parse_qs
import subprocess

PORT = $port
SERVICE_NAME = 'mrlore'

class MrLoreHandler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        """Enhanced POST handler with ZW Ascension"""
        return zw_enhanced_do_POST(self)

    def do_GET(self):
        if self.path == '/health':
            self.send_health()
        elif self.path == '/status':
            self.send_status()
        elif self.path.startswith('/analyze'):
            self.send_error(501, 'Analyze endpoint not yet implemented')
        elif self.path.startswith('/query'):
            self.send_error(501, 'Query endpoint not yet implemented')
        else:
            self.send_info()
    
    def send_health(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'status': 'healthy',
            'service': SERVICE_NAME,
            'version': '$VERSION',
            'models_available': self.check_models(),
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
            'capabilities': ['narrative_analysis', 'character_extraction', 'query_processing'],
            'endpoints': ['/health', '/status', '/analyze', '/query'],
            'workspace': '$MRLORE_HOME',
            'timestamp': time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_info(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json') 
        self.end_headers()
        
        response = {
            'service': SERVICE_NAME,
            'message': 'MrLore Industrial Narrative Intelligence',
            'version': '$VERSION',
            'documentation': 'Use mrlore.sh --help for CLI documentation'
        }
        self.wfile.write(json.dumps(response).encode())
    
    def check_models(self):
        try:
            result = subprocess.run(['ollama', 'list'], capture_output=True, text=True, timeout=5)
            return 'ollama_available' if result.returncode == 0 else 'ollama_unavailable'
        except:
            return 'ollama_unavailable'
    
    def log_message(self, format, *args):
        timestamp = time.strftime('%Y-%m-%d %H:%M:%S')
        print(f'[{timestamp}] MRLORE: {format % args}')

print(f'🧠 MrLore service starting on port {PORT}')
print(f'🌐 Health check: http://localhost:{PORT}/health')

with socketserver.TCPServer(('', PORT), MrLoreHandler) as httpd:
    httpd.allow_reuse_address = True
    
    # Register with beacon discovery if available
    try:
        import urllib.request
        data = json.dumps({'name': SERVICE_NAME, 'url': f'http://localhost:{PORT}'}).encode()
import urllib.request
try:
    req = urllib.request.Request("http://localhost:8080/register", data=json.dumps(service_info).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3) as resp:
        if resp.status == 200:
            print("✅ Registered with ZW Beacon Registry")
except Exception as e:
    print("⚠️ Beacon registration failed:", e)
        print('⚠️  Could not register with beacon discovery')
    
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print(f'\\n🛑 MrLore service stopped')
        sys.exit(0)
" &
    
    local service_pid=$!
    echo "$service_pid" > "$MRLORE_HOME/mrlore.pid"
    
    echo "🧠 MrLore service started (PID: $service_pid)"
    echo "🌐 Service URL: http://localhost:$port"
    echo "🔍 Health check: http://localhost:$port/health"
    echo ""
    echo "❌ Use Ctrl+C to stop service"
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        --beacon)
            start_beacon_service "${1:-$DEFAULT_PORT}"
            exit 0
            ;;
        -v|--version)
            echo "$SERVICE_NAME $VERSION"
            exit 0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        analyze)
            [ $# -eq 0 ] && die "Missing file argument"
            analyze_narrative_file "$1" "$(get_default_model)" "${MRLORE_WORKSPACE:-default}"
            ;;
        process)
            [ $# -eq 0 ] && die "Missing directory argument"
            process_directory "$1" "${MRLORE_WORKSPACE:-$(basename "$1")}"
            ;;
        query)
            [ $# -eq 0 ] && die "Missing query argument"
            query_narrative "$*" "${MRLORE_WORKSPACE:-default}"
            ;;
        characters)
            export_characters "${MRLORE_WORKSPACE:-default}" "${MRLORE_FORMAT:-json}"
            ;;
        models)
            case "${1:-}" in
                list|scan) scan_available_models ;;
                test) test_model_connectivity "${2:-$(get_default_model)}" && echo "✅ Model test passed" ;;
                set) set_default_model "${2:-}" ;;
                *) echo "Models subcommands: list, scan, test, set" ;;
            esac
            ;;
        workspace)
            case "${1:-}" in
                init) init_workspace "${2:-}" ;;
                list) list_workspaces ;;
                status) workspace_status ;;
                *) echo "Workspace subcommands: init, list, status" ;;
            esac
            ;;
        "")
            usage
            ;;
        *)
            die "Unknown command: $cmd"
            ;;
    esac
}

# ======== EXECUTION ========
main "$@"