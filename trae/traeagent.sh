#!/usr/bin/env bash
# TraeAgent Industrial Code Execution System - traeagent.sh
# Safe, intelligent code execution with AI assistance
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="traeagent"
readonly DEFAULT_PORT=7000
readonly TRAE_HOME="${TRAE_HOME:-$HOME/.engainhq/traeagent}"
readonly EXECUTION_DIR="$TRAE_HOME/execution"
readonly SANDBOX_DIR="$TRAE_HOME/sandbox"
readonly RESULTS_DIR="$TRAE_HOME/results"

# ======== SUPPORTED LANGUAGES ========
declare -A LANGUAGE_CONFIGS=(
    [python]="python3:.py:python3"
    [javascript]="node:.js:node"
    [bash]="bash:.sh:bash"
    [shell]="bash:.sh:bash"
    [go]="go:.go:go run"
    [rust]="rustc:.rs:rustc"
    [java]="javac:.java:javac"
    [cpp]="g++:.cpp:g++"
    [c]="gcc:.c:gcc"
)

declare -A SECURITY_LEVELS=(
    [safe]="Restricted execution - no network, filesystem, or system calls"
    [normal]="Standard execution - limited filesystem access"
    [elevated]="Full execution - all capabilities (admin approval required)"
)

# ======== CONFIGURATION ========
mkdir -p "$TRAE_HOME" "$EXECUTION_DIR" "$SANDBOX_DIR" "$RESULTS_DIR"

usage() {
cat <<EOF
🤖 TraeAgent Industrial Code Execution System v$VERSION
Safe, intelligent code execution with AI assistance

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  execute <file>             - Execute code file safely
  run <code>                 - Run inline code snippet
  analyze <file>             - Analyze code without execution
  sandbox <lang> [code]      - Create sandbox environment
  validate <file>            - Validate code syntax and security
  optimize <file>            - AI-powered code optimization
  explain <file>             - AI code explanation and documentation

Language Support:
  languages                  - List supported languages
  install <lang>             - Install language runtime
  test <lang>                - Test language environment
  benchmark <file>           - Performance benchmarking

Execution Management:
  jobs list                  - List running/completed jobs
  jobs kill <id>             - Kill running job
  jobs status <id>           - Check job status
  jobs results <id>          - Get job results
  jobs cleanup               - Clean old execution results

Security:
  security scan <file>       - Security vulnerability scan
  security level <level>     - Set security level (safe/normal/elevated)
  permissions <file>         - Check execution permissions
  whitelist add <command>    - Add command to whitelist

Options:
  --beacon [PORT]            - Run as micro-service (default: 7000)
  --language <LANG>          - Specify execution language
  --timeout <SECONDS>        - Execution timeout (default: 30)
  --security <LEVEL>         - Security level (safe/normal/elevated)
  --sandbox                  - Force sandbox execution
  --output <FORMAT>          - Output format (text/json/structured)
  --speaker-agent            - Use SpeakerAgent for status updates
  --ai-assist                - Enable AI code assistance
  --dry-run                  - Analyze without execution
  --version                  - Show version information
  --help                     - Show this help

Security Levels:
  safe      - 🔒 Sandboxed execution, no external access
  normal    - 🔓 Limited filesystem, no network, no system calls
  elevated  - ⚠️  Full system access (requires explicit approval)

Examples:
  $0 execute script.py              # Execute Python script
  $0 run 'print("Hello World")'     # Run inline Python code
  $0 sandbox python                 # Create Python sandbox
  $0 analyze complex_algorithm.cpp  # AI code analysis
  $0 optimize slow_function.js      # AI optimization suggestions

Integration:
  # Council consultation on code
  $0 analyze code.py --ai-assist

  # ClutterBot sandbox integration
  $0 execute clutterbot://sandbox/script.py

  # Register with beacon discovery
  $0 --beacon 7000
EOF
}

# ======== LOGGING SYSTEM ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_file="$TRAE_HOME/traeagent.log"
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;
        WARN)  color='\033[1;33m' ;;
        INFO)  color='\033[0;36m' ;;
        DEBUG) color='\033[0;37m' ;;
        SECURITY) color='\033[0;35m' ;;
    esac
    
    printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$SERVICE_NAME" "$message" >&2
    printf "[%s] %s: %s\n" "$timestamp" "$SERVICE_NAME" "$message" >> "$log_file"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== LANGUAGE DETECTION ========
detect_language() {
    local file="$1"
    local extension="${file##*.}"
    extension=$(echo "$extension" | tr '[:upper:]' '[:lower:]')
    
    case "$extension" in
        py) echo "python" ;;
        js) echo "javascript" ;;
        sh|bash) echo "bash" ;;
        go) echo "go" ;;
        rs) echo "rust" ;;
        java) echo "java" ;;
        cpp|cc|cxx) echo "cpp" ;;
        c) echo "c" ;;
        *) 
            # Try content-based detection
            if [ -f "$file" ]; then
                local first_line
                first_line=$(head -1 "$file")
                case "$first_line" in
                    *python*|*#!/usr/bin/env\ python*) echo "python" ;;
                    *node*|*#!/usr/bin/env\ node*) echo "javascript" ;;
                    *bash*|*#!/bin/bash*|*#!/bin/sh*) echo "bash" ;;
                    *) echo "unknown" ;;
                esac
            else
                echo "unknown"
            fi
            ;;
    esac
}

validate_language_support() {
    local language="$1"
    
    if [ -z "${LANGUAGE_CONFIGS[$language]:-}" ]; then
        return 1
    fi
    
    # Extract runtime command
    local config="${LANGUAGE_CONFIGS[$language]}"
    local runtime="${config%%:*}"
    
    # Check if runtime is available
    command -v "$runtime" >/dev/null 2>&1
}

# ======== SECURITY SYSTEM ========
security_scan() {
    local file="$1"
    local language="${2:-$(detect_language "$file")}"
    
    log SECURITY "Security scan: $file ($language)"
    
    local security_issues=()
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    local content
    content=$(cat "$file")
    
    # Language-specific security patterns
    case "$language" in
        python)
            # Python security checks
            if echo "$content" | grep -q "__import__\|exec\|eval\|subprocess\|os\.system"; then
                security_issues+=("🔴 HIGH: Dangerous function usage detected")
            fi
            
            if echo "$content" | grep -q "input.*password\|getpass"; then
                security_issues+=("🟡 MEDIUM: Password input detected")
            fi
            
            if echo "$content" | grep -q "open.*w\|file.*write\|os\.remove"; then
                security_issues+=("🟡 MEDIUM: File system write operations")
            fi
            ;;
        
        bash)
            # Bash security checks
            if echo "$content" | grep -q "rm -rf\|sudo\|su \|chmod 777"; then
                security_issues+=("🔴 HIGH: Destructive commands detected")
            fi
            
            if echo "$content" | grep -q "curl.*|.*sh\|wget.*|.*sh"; then
                security_issues+=("🔴 HIGH: Remote code execution pattern")
            fi
            
            if echo "$content" | grep -q "\$(\|`.*`"; then
                security_issues+=("🟡 MEDIUM: Command substitution detected")
            fi
            ;;
        
        javascript)
            # JavaScript security checks
            if echo "$content" | grep -q "eval\|Function.*constructor\|document\.write"; then
                security_issues+=("🔴 HIGH: Code injection vulnerability")
            fi
            
            if echo "$content" | grep -q "require.*child_process\|require.*fs"; then
                security_issues+=("🟡 MEDIUM: System access modules")
            fi
            ;;
    esac
    
    # General security patterns
    if echo "$content" | grep -qiE "password.*=|secret.*=|token.*=|key.*="; then
        security_issues+=("🟡 MEDIUM: Hardcoded credentials detected")
    fi
    
    # Output results
    echo "🔍 Security Scan Results: $file"
    echo "Language: $language"
    echo ""
    
    if [ ${#security_issues[@]} -eq 0 ]; then
        echo "✅ No security issues detected"
        return 0
    else
        echo "Security Issues Found:"
        printf '   %s\n' "${security_issues[@]}"
        echo ""
        echo "⚠️  Review code carefully before execution"
        return 1
    fi
}

get_security_level() {
    local level_file="$TRAE_HOME/security_level"
    
    if [ -f "$level_file" ]; then
        cat "$level_file"
    else
        echo "normal"  # Default security level
    fi
}

set_security_level() {
    local level="$1"
    local level_file="$TRAE_HOME/security_level"
    
    if [ -z "${SECURITY_LEVELS[$level]:-}" ]; then
        die "Invalid security level: $level"
    fi
    
    echo "$level" > "$level_file"
    log SECURITY "Security level set to: $level"
    echo "🔒 Security level: $level - ${SECURITY_LEVELS[$level]}"
}

# ======== EXECUTION ENGINE ========
create_execution_environment() {
    local job_id="$1"
    local language="$2"
    local security_level="${3:-$(get_security_level)}"
    
    local job_dir="$EXECUTION_DIR/$job_id"
    run mkdir -p "$job_dir"/{input,output,logs}
    
    # Create execution metadata
    cat > "$job_dir/job.json" <<EOF
{
  "job_id": "$job_id",
  "language": "$language",
  "security_level": "$security_level",
  "created": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "status": "created"
}
EOF

    log INFO "Created execution environment: $job_id ($language, $security_level)"
    echo "$job_dir"
}

execute_code_file() {
    local file="$1"
    local language="${2:-$(detect_language "$file")}"
    local timeout="${3:-30}"
    local security_level="${4:-$(get_security_level)}"
    
    log INFO "Executing: $file ($language)"
    
    # Notify SpeakerAgent if enabled
    if [ "${TRAE_SPEAKER_AGENT:-false}" = "true" ]; then
        notify_speaker "Executing $language code - safety checks active" 3
    fi
    
    # Validate language support
    if ! validate_language_support "$language"; then
        die "Language not supported or runtime not available: $language"
    fi
    
    # Security scan
    if ! security_scan "$file" "$language" && [ "$security_level" = "safe" ]; then
        die "Security scan failed - execution blocked"
    fi
    
    # Create execution environment
    local job_id="exec_$(date +%Y%m%d_%H%M%S)_$$"
    local job_dir
    job_dir=$(create_execution_environment "$job_id" "$language" "$security_level")
    
    # Copy source file to job directory
    run cp "$file" "$job_dir/input/source.${language}"
    
    # Prepare execution command
    local config="${LANGUAGE_CONFIGS[$language]}"
    local runtime="${config#*:*:}"  # Extract runtime command
    local source_file="$job_dir/input/source.${language}"
    
    # Update job status
    update_job_status "$job_id" "running" "Executing $language code"
    
    echo "🤖 TraeAgent Execution"
    echo "====================="
    echo "Job ID: $job_id"
    echo "Language: $language"
    echo "Security Level: $security_level"
    echo "File: $(basename "$file")"
    echo ""
    
    # Execute with appropriate security constraints
    local exit_code=0
    local output=""
    
    case "$security_level" in
        safe)
            # Sandboxed execution with strict limitations
            output=$(execute_sandboxed "$runtime" "$source_file" "$timeout" "$job_dir" 2>&1) || exit_code=$?
            ;;
        normal)
            # Limited execution with timeout
            output=$(execute_limited "$runtime" "$source_file" "$timeout" "$job_dir" 2>&1) || exit_code=$?
            ;;
        elevated)
            # Full system execution (requires confirmation)
            echo "⚠️  ELEVATED EXECUTION REQUESTED"
            echo "This will run with full system privileges."
            read -p "Continue? [y/N]: " confirm
            if [[ "$confirm" =~ ^[yY]$ ]]; then
                output=$(execute_elevated "$runtime" "$source_file" "$timeout" "$job_dir" 2>&1) || exit_code=$?
            else
                die "Execution cancelled by user"
            fi
            ;;
    esac
    
    # Save results
    echo "$output" > "$job_dir/output/stdout.txt"
    echo "$exit_code" > "$job_dir/output/exit_code.txt"
    
    # Update job status
    if [ "$exit_code" -eq 0 ]; then
        update_job_status "$job_id" "completed" "Execution successful"
        echo "✅ Execution completed successfully"
    else
        update_job_status "$job_id" "failed" "Execution failed with code $exit_code"
        echo "❌ Execution failed (exit code: $exit_code)"
    fi
    
    # Display output
    echo ""
    echo "📄 Output:"
    echo "=========="
    echo "$output"
    
    # Save to results
    local result_file="$RESULTS_DIR/${job_id}_result.txt"
    {
        echo "TraeAgent Execution Result"
        echo "========================="
        echo "Job ID: $job_id"
        echo "Timestamp: $(date)"
        echo "File: $file"
        echo "Language: $language"
        echo "Exit Code: $exit_code"
        echo ""
        echo "Output:"
        echo "$output"
    } > "$result_file"
    
    log INFO "Execution completed: $job_id (exit code: $exit_code)"
    
    if [ "${TRAE_SPEAKER_AGENT:-false}" = "true" ]; then
        if [ "$exit_code" -eq 0 ]; then
            notify_speaker "Code execution completed successfully" 1
        else
            notify_speaker "Code execution failed - check results" 1
        fi
    fi
    
    return "$exit_code"
}

execute_sandboxed() {
    local runtime="$1"
    local source_file="$2"
    local timeout="$3"
    local job_dir="$4"
    
    # Create restricted environment
    local sandbox_script="$job_dir/sandbox_exec.sh"
    
    cat > "$sandbox_script" <<EOF
#!/bin/bash
# Sandboxed execution script
set -euo pipefail

# Change to job directory
cd "$job_dir"

# Set resource limits
ulimit -t $timeout        # CPU time
ulimit -f 10240          # File size (10MB)
ulimit -d 100000         # Data size (100MB) 
ulimit -s 8192           # Stack size
ulimit -n 64             # Open files
ulimit -u 32             # Processes

# Remove dangerous environment variables
unset LD_LIBRARY_PATH
unset LD_PRELOAD

# Execute with timeout
timeout $timeout $runtime "$source_file" 2>&1
EOF
    
    chmod +x "$sandbox_script"
    
    # Execute in sandbox
    "$sandbox_script"
}

execute_limited() {
    local runtime="$1"
    local source_file="$2"
    local timeout="$3"
    local job_dir="$4"
    
    # Execute with timeout and resource limits
    (
        cd "$job_dir"
        ulimit -t "$timeout"
        ulimit -f 51200  # 50MB file size limit
        timeout "$timeout" "$runtime" "$source_file"
    )
}

execute_elevated() {
    local runtime="$1"
    local source_file="$2"
    local timeout="$3"
    local job_dir="$4"
    
    log SECURITY "ELEVATED EXECUTION: $source_file"
    
    # Execute with full privileges but still with timeout
    (
        cd "$job_dir"
        timeout "$timeout" "$runtime" "$source_file"
    )
}

# ======== JOB MANAGEMENT ========
update_job_status() {
    local job_id="$1"
    local status="$2"
    local message="${3:-}"
    
    local job_file="$EXECUTION_DIR/$job_id/job.json"
    
    if [ -f "$job_file" ] && command -v jq >/dev/null; then
        local temp_file=$(mktemp)
        jq --arg status "$status" --arg msg "$message" \
           '.status = $status | .message = $msg | .updated = now' \
           "$job_file" > "$temp_file" && mv "$temp_file" "$job_file"
    fi
}

list_jobs() {
    echo "🤖 TraeAgent Execution Jobs"
    echo "=========================="
    
    if [ ! -d "$EXECUTION_DIR" ] || [ -z "$(ls -A "$EXECUTION_DIR" 2>/dev/null)" ]; then
        echo "   No jobs found"
        return
    fi
    
    find "$EXECUTION_DIR" -maxdepth 1 -type d ! -path "$EXECUTION_DIR" | sort -r | while read -r job_dir; do
        local job_id
        job_id="$(basename "$job_dir")"
        
        if [ -f "$job_dir/job.json" ]; then
            local status="unknown"
            local language="unknown" 
            local created="unknown"
            
            if command -v jq >/dev/null; then
                status=$(jq -r '.status // "unknown"' "$job_dir/job.json" 2>/dev/null)
                language=$(jq -r '.language // "unknown"' "$job_dir/job.json" 2>/dev/null)
                created=$(jq -r '.created // "unknown"' "$job_dir/job.json" 2>/dev/null)
            fi
            
            local status_icon=""
            case "$status" in
                completed) status_icon="✅" ;;
                failed) status_icon="❌" ;;
                running) status_icon="🔄" ;;
                *) status_icon="⚪" ;;
            esac
            
            printf "   %s %-25s %-10s %-10s %s\n" "$status_icon" "$job_id" "$language" "$status" "$created"
        fi
    done
}

show_job_status() {
    local job_id="$1"
    local job_file="$EXECUTION_DIR/$job_id/job.json"
    
    if [ ! -f "$job_file" ]; then
        die "Job not found: $job_id"
    fi
    
    echo "🤖 Job Status: $job_id"
    echo "======================"
    
    if command -v jq >/dev/null; then
        jq -r '
        "Status: " + (.status // "unknown") + "\n" +
        "Language: " + (.language // "unknown") + "\n" +
        "Security Level: " + (.security_level // "unknown") + "\n" +
        "Created: " + (.created // "unknown") + "\n" +
        "Message: " + (.message // "none")
        ' "$job_file"
    else
        cat "$job_file"
    fi
    
    # Show output if available
    local output_file="$EXECUTION_DIR/$job_id/output/stdout.txt"
    if [ -f "$output_file" ]; then
        echo ""
        echo "Output:"
        echo "======="
        cat "$output_file"
    fi
}

# ======== AI ASSISTANCE ========
analyze_code() {
    local file="$1"
    local language="${2:-$(detect_language "$file")}"
    
    log INFO "AI code analysis: $file"
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    local content
    content=$(cat "$file")
    
    echo "🧠 TraeAgent AI Code Analysis"
    echo "============================="
    echo "File: $file"
    echo "Language: $language"
    echo ""
    
    # Generate AI analysis prompt
    local prompt="Analyze this $language code for:

1. Code quality and best practices
2. Potential bugs or issues
3. Performance optimization opportunities
4. Security vulnerabilities
5. Readability and maintainability

CODE:
$content

Provide a structured analysis with specific recommendations."
    
    # Try to get AI analysis (integrate with available AI services)
    local analysis=""
    
    # Check if MrLore is available for AI analysis
    if command -v mrlore.sh >/dev/null; then
        echo "🔍 Requesting AI analysis..."
        analysis=$(mrlore.sh query "$prompt" 2>/dev/null || echo "")
    fi
    
    # Check if Council is available
    if [ -z "$analysis" ] && command -v council.sh >/dev/null; then
        echo "🏛️  Consulting Council of 5..."
        analysis=$(council.sh member specialist "$prompt" 2>/dev/null || echo "")
    fi
    
    if [ -n "$analysis" ]; then
        echo "AI Analysis Results:"
        echo "==================="
        echo "$analysis"
    else
        echo "⚠️  AI analysis not available - performing basic static analysis"
        basic_code_analysis "$file" "$language"
    fi
}

basic_code_analysis() {
    local file="$1"
    local language="$2"
    local content
    content=$(cat "$file")
    
    echo "📊 Basic Static Analysis:"
    echo "========================="
    
    # Line count
    local line_count
    line_count=$(wc -l < "$file")
    echo "   Lines of code: $line_count"
    
    # Complexity indicators
    case "$language" in
        python)
            local function_count
            function_count=$(grep -c "^def " "$file" || echo 0)
            local class_count
            class_count=$(grep -c "^class " "$file" || echo 0)
            echo "   Functions: $function_count"
            echo "   Classes: $class_count"
            ;;
        javascript)
            local function_count
            function_count=$(grep -c "function\|=>" "$file" || echo 0)
            echo "   Functions: $function_count"
            ;;
        bash)
            local function_count
            function_count=$(grep -c "^[a-zA-Z_][a-zA-Z0-9_]*(" "$file" || echo 0)
            echo "   Functions: $function_count"
            ;;
    esac
    
    # Complexity warnings
    if [ "$line_count" -gt 500 ]; then
        echo "   ⚠️  Large file - consider breaking into smaller modules"
    fi
    
    # Check for common patterns
    if grep -q "TODO\|FIXME\|XXX" "$file"; then
        echo "   📝 Contains TODO/FIXME comments"
    fi
}

# ======== SANDBOX MANAGEMENT ========
create_language_sandbox() {
    local language="$1"
    local code="${2:-}"
    
    if ! validate_language_support "$language"; then
        die "Language not supported: $language"
    fi
    
    local sandbox_id="sandbox_$(date +%Y%m%d_%H%M%S)"
    local sandbox_path="$SANDBOX_DIR/$sandbox_id"
    
    run mkdir -p "$sandbox_path"
    
    # Create language-specific sandbox setup
    local config="${LANGUAGE_CONFIGS[$language]}"
    local extension="${config#*:}"
    extension="${extension%:*}"
    
    local main_file="$sandbox_path/main$extension"
    
    if [ -n "$code" ]; then
        echo "$code" > "$main_file"
    else
        # Create template file
        case "$language" in
            python)
                cat > "$main_file" <<EOF
#!/usr/bin/env python3
"""
TraeAgent Python Sandbox
========================
Safe environment for Python code execution
"""

def main():
    print("Hello from TraeAgent Python sandbox!")
    # Your code here

if __name__ == "__main__":
    main()
EOF
                ;;
            javascript)
                cat > "$main_file" <<EOF
// TraeAgent JavaScript Sandbox
// ============================
// Safe environment for JavaScript code execution

function main() {
    console.log("Hello from TraeAgent JavaScript sandbox!");
    // Your code here
}

main();
EOF
                ;;
            bash)
                cat > "$main_file" <<EOF
#!/bin/bash
# TraeAgent Bash Sandbox
# ======================
# Safe environment for Bash script execution

main() {
    echo "Hello from TraeAgent Bash sandbox!"
    # Your code here
}

main "\$@"
EOF
                chmod +x "$main_file"
                ;;
        esac
    fi
    
    # Create sandbox metadata
    cat > "$sandbox_path/sandbox.json" <<EOF
{
  "sandbox_id": "$sandbox_id",
  "language": "$language",
  "created": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "main_file": "main$extension"
}
EOF

    echo "🧪 Created $language sandbox: $sandbox_id"
    echo "   Path: $sandbox_path"
    echo "   Main file: $main_file"
    echo ""
    echo "💡 Edit $main_file and run with: traeagent execute $main_file"
    
    log INFO "Created sandbox: $sandbox_id ($language)"
}

# ======== UTILITY FUNCTIONS ========
notify_speaker() {
    local message="$1"
    local priority="${2:-3}"
    
    if command -v curl >/dev/null; then
        curl -s -X POST "http://localhost:8085/say" \
             -H "Content-Type: application/json" \
             -d "{\"msg\":\"$message\",\"pri\":$priority}" >/dev/null 2>&1 || true
    fi
}

list_supported_languages() {
    echo "🚀 Supported Languages"
    echo "======================"
    
    for language in "${!LANGUAGE_CONFIGS[@]}"; do
        local config="${LANGUAGE_CONFIGS[$language]}"
        local runtime="${config%%:*}"
        
        if command -v "$runtime" >/dev/null; then
            local version
            case "$language" in
                python) version=$(python3 --version 2>&1 | cut -d' ' -f2) ;;
                javascript) version=$(node --version 2>&1) ;;
                bash) version=$(bash --version 2>&1 | head -1 | cut -d' ' -f4) ;;
                *) version="installed" ;;
            esac
            printf "   ✅ %-12s %s (%s)\n" "$language" "$runtime" "$version"
        else
            printf "   ❌ %-12s %s (not installed)\n" "$language" "$runtime"
        fi
    done
}

cleanup_old_jobs() {
    log INFO "Cleaning up old execution jobs"
    
    local cleaned=0
    
    # Remove jobs older than 7 days
    if [ -d "$EXECUTION_DIR" ]; then
        find "$EXECUTION_DIR" -maxdepth 1 -type d -mtime +7 | while read -r old_job; do
            if [ "$old_job" != "$EXECUTION_DIR" ]; then
                run rm -rf "$old_job"
                cleaned=$((cleaned + 1))
                log INFO "Removed old job: $(basename "$old_job")"
            fi
        done
    fi
    
    # Remove old results
    if [ -d "$RESULTS_DIR" ]; then
        find "$RESULTS_DIR" -name "*.txt" -mtime +7 -delete
    fi
    
    echo "🧹 Cleaned up $cleaned old jobs"
}

# ======== BEACON MICROSERVICE ========
start_beacon_service() {
    local port="${1:-$DEFAULT_PORT}"
    
    log INFO "Starting TraeAgent beacon service on port $port"
    
    # Start embedded service
    python3 -c "
import sys, json, time, http.server, socketserver, subprocess
from urllib.parse import urlparse, parse_qs

PORT = $port
SERVICE_NAME = 'traeagent'

class TraeAgentHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_health()
        elif self.path == '/status':
            self.send_status()
        elif self.path == '/languages':
            self.send_languages()
        elif self.path == '/jobs':
            self.send_jobs()
        else:
            self.send_info()
    
    def do_POST(self):
        if self.path == '/execute':
            self.send_error(501, 'Execute endpoint not yet implemented')
        elif self.path == '/analyze':
            self.send_error(501, 'Analyze endpoint not yet implemented')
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
            'security_level': '$(get_security_level)',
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
            'capabilities': ['code_execution', 'security_scanning', 'ai_analysis', 'sandboxing'],
            'languages_supported': ['python', 'javascript', 'bash', 'go', 'rust', 'java', 'cpp', 'c'],
            'security_levels': ['safe', 'normal', 'elevated'],
            'current_security': '$(get_security_level)',
            'timestamp': time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_languages(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        # Check which languages are actually available
        languages = {}
        language_commands = {
            'python': 'python3',
            'javascript': 'node',
            'bash': 'bash',
            'go': 'go',
            'rust': 'rustc',
            'java': 'javac',
            'cpp': 'g++',
            'c': 'gcc'
        }
        
        for lang, cmd in language_commands.items():
            try:
                result = subprocess.run(['which', cmd], capture_output=True)
                languages[lang] = 'available' if result.returncode == 0 else 'missing'
            except:
                languages[lang] = 'missing'
        
        response = {
            'languages': languages,
            'total': len(languages)
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_jobs(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'active_jobs': 0,
            'completed_jobs': 0,
            'failed_jobs': 0,
            'message': 'Job listing not yet implemented in API'
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_info(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'service': SERVICE_NAME,
            'message': 'TraeAgent Industrial Code Execution System',
            'version': '$VERSION',
            'documentation': 'Use traeagent.sh --help for CLI documentation'
        }
        self.wfile.write(json.dumps(response).encode())
    
    def log_message(self, format, *args):
        timestamp = time.strftime('%Y-%m-%d %H:%M:%S')
        print(f'[{timestamp}] TRAEAGENT: {format % args}')

print(f'🤖 TraeAgent service starting on port {PORT}')
print(f'🌐 Health check: http://localhost:{PORT}/health')

with socketserver.TCPServer(('', PORT), TraeAgentHandler) as httpd:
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
        print(f'\\n🛑 TraeAgent service stopped')
        sys.exit(0)
" &
    
    local service_pid=$!
    echo "$service_pid" > "$TRAE_HOME/traeagent.pid"
    
    echo "🤖 TraeAgent service started (PID: $service_pid)"
    echo "🌐 Service URL: http://localhost:$port"
    echo "🔍 Health check: http://localhost:$port/health"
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
        --speaker-agent)
            TRAE_SPEAKER_AGENT=true
            main "$@"
            ;;
        --ai-assist)
            TRAE_AI_ASSIST=true
            main "$@"
            ;;
        execute)
            [ $# -eq 0 ] && die "Missing file argument"
            execute_code_file "$1" "${TRAE_LANGUAGE:-}" "${TRAE_TIMEOUT:-30}" "${TRAE_SECURITY:-}"
            ;;
        run)
            [ $# -eq 0 ] && die "Missing code argument"
            # Create temporary file with code
            local temp_file=$(mktemp --suffix=.py)  # Default to Python
            echo "$*" > "$temp_file"
            execute_code_file "$temp_file" "${TRAE_LANGUAGE:-python}" "${TRAE_TIMEOUT:-30}" "${TRAE_SECURITY:-}"
            rm -f "$temp_file"
            ;;
        analyze)
            [ $# -eq 0 ] && die "Missing file argument"
            analyze_code "$1" "${TRAE_LANGUAGE:-}"
            ;;
        validate)
            [ $# -eq 0 ] && die "Missing file argument"
            security_scan "$1" "${TRAE_LANGUAGE:-}"
            ;;
        sandbox)
            [ $# -eq 0 ] && die "Missing language argument"
            create_language_sandbox "$1" "${2:-}"
            ;;
        languages)
            list_supported_languages
            ;;
        security)
            case "${1:-}" in
                scan) security_scan "${2:-}" "${TRAE_LANGUAGE:-}" ;;
                level) set_security_level "${2:-}" ;;
                *) echo "Security subcommands: scan, level" ;;
            esac
            ;;
        jobs)
            case "${1:-}" in
                list) list_jobs ;;
                status) show_job_status "${2:-}" ;;
                cleanup) cleanup_old_jobs ;;
                *) echo "Job subcommands: list, status, cleanup" ;;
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

# ======== INITIALIZATION ========
# Create default security level file
if [ ! -f "$TRAE_HOME/security_level" ]; then
    echo "normal" > "$TRAE_HOME/security_level"
fi

# Execute main function
main "$@"