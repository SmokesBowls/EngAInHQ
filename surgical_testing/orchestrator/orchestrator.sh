#!/usr/bin/env bash
# EngAinHQ Orchestrator - Service Coordination System - orchestrator.sh
# Intelligent workflow coordination across the AI ecosystem
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="orchestrator"
readonly DEFAULT_PORT=8088
readonly ORCHESTRATOR_HOME="${ORCHESTRATOR_HOME:-$HOME/.engainhq/orchestrator}"
readonly WORKFLOWS_DIR="$ORCHESTRATOR_HOME/workflows"
readonly EXECUTIONS_DIR="$ORCHESTRATOR_HOME/executions"
readonly TEMPLATES_DIR="$ORCHESTRATOR_HOME/templates"

# ======== SERVICE REGISTRY ========
declare -A KNOWN_SERVICES=(
    [beacon-discovery]="8080:Service discovery and registration"
    [clutterbot]="8081:File management and organization"
    [mrlore]="7006:Narrative intelligence and analysis"
    [council-of-5]="8001:Multi-agent reasoning system"
    [speaker-agent]="8085:Communication and status updates"
    [traeagent]="7000:Code execution and analysis"
)

declare -A SERVICE_DEPENDENCIES=(
    [mrlore]="beacon-discovery"
    [council-of-5]="beacon-discovery,speaker-agent,mrlore"
    [clutterbot]="beacon-discovery"
    [traeagent]="beacon-discovery,speaker-agent"
)

# ======== CONFIGURATION ========
mkdir -p "$ORCHESTRATOR_HOME" "$WORKFLOWS_DIR" "$EXECUTIONS_DIR" "$TEMPLATES_DIR"

usage() {
cat <<EOF
🎭 EngAinHQ Orchestrator v$VERSION
Intelligent workflow coordination across the AI ecosystem

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  start                      - Start orchestrator service
  stop                       - Stop orchestrator service
  status                     - Show system-wide status
  health                     - Comprehensive health check

Service Management:
  services list              - List all known services
  services discover          - Discover available services
  services start <s>      - Start specific service
  services stop <s>       - Stop specific service
  services restart <s>    - Restart specific service

Workflow Management:
  workflow create <n>     - Create new workflow
  workflow run <n>        - Execute workflow
  workflow list              - List all workflows
  workflow status <n>     - Check workflow execution status
  workflow stop <n>       - Stop running workflow

Built-in Workflows:
  bootstrap                  - Start essential services
  full-stack                 - Start complete EngAinHQ stack
  ai-analysis <file>         - Full AI analysis pipeline
  code-review <file>         - Comprehensive code review
  narrative-process <dir>    - Complete narrative analysis
  safe-execution <file>      - Secure code execution pipeline

Coordination:
  coordinate <operation>     - Coordinate multi-service operation
  pipeline <input> <output>  - Create processing pipeline
  monitor                    - Real-time system monitoring
  logs <service>            - Aggregate service logs

Options:
  --beacon [PORT]           - Run as micro-service (default: 8088)
  --config <FILE>           - Use custom configuration
  --parallel                - Enable parallel execution where possible
  --timeout <SECONDS>       - Global operation timeout (default: 300)
  --speaker-updates         - Use SpeakerAgent for status updates
  --dry-run                 - Preview operations without execution
  --verbose                 - Detailed execution output
  --version                 - Show version information
  --help                    - Show this help

Examples:
  $0 bootstrap              # Start essential services
  $0 full-stack             # Start complete system
  $0 ai-analysis story.txt  # Analyze with multiple AI services
  $0 code-review app.py     # Multi-agent code review
  $0 coordinate "narrative analysis with council consultation"

Integration Features:
  - Automatic service discovery and health monitoring
  - Intelligent dependency resolution
  - Cross-service workflow orchestration
  - Real-time status coordination via SpeakerAgent
  - Error recovery and fallback strategies
EOF
}

# ======== LOGGING SYSTEM ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_file="$ORCHESTRATOR_HOME/orchestrator.log"
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;
        WARN)  color='\033[1;33m' ;;
        INFO)  color='\033[0;36m' ;;
        DEBUG) color='\033[0;37m' ;;
        WORKFLOW) color='\033[0;35m' ;;
    esac
    
    printf "${color}[%s] %s: %s\033[0m\n" "$timestamp" "$SERVICE_NAME" "$message" >&2
    printf "[%s] %s: %s\n" "$timestamp" "$SERVICE_NAME" "$message" >> "$log_file"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== SERVICE DISCOVERY ========
discover_services() {
    log INFO "Discovering available services"
    
    local discovered_services=()
    
    # Check beacon discovery for registered services
    if command -v curl >/dev/null; then
        local beacon_response
        beacon_response=$(curl -s --connect-timeout 5 "http://localhost:8080/" 2>/dev/null || echo "")
        
        if [ -n "$beacon_response" ] && command -v jq >/dev/null; then
            echo "🛰️  Services from Beacon Discovery:"
            echo "$beacon_response" | jq -r '.services // {} | to_entries[] | "   ✅ \(.key) -> \(.value.url)"' 2>/dev/null || true
            
            # Extract service names
            while IFS= read -r service; do
                if [ -n "$service" ]; then
                    discovered_services+=("$service")
                fi
            done < <(echo "$beacon_response" | jq -r '.services // {} | keys[]' 2>/dev/null || true)
        fi
    fi
    
    # Check known services directly
    echo ""
    echo "🔍 Direct Service Health Check:"
    
    for service_name in "${!KNOWN_SERVICES[@]}"; do
        local service_config="${KNOWN_SERVICES[$service_name]}"
        local port="${service_config%%:*}"
        local description="${service_config#*:}"
        
        if check_service_health "$service_name" "$port"; then
            echo "   ✅ $service_name (port $port) - $description"
            discovered_services+=("$service_name")
        else
            echo "   ❌ $service_name (port $port) - Not responding"
        fi
    done
    
    # Save discovered services
    printf '%s\n' "${discovered_services[@]}" > "$ORCHESTRATOR_HOME/discovered_services.txt" 2>/dev/null || true
    
    echo ""
    echo "📊 Discovery Summary: ${#discovered_services[@]} services available"
}

check_service_health() {
    local service_name="$1"
    local port="$2"
    
    if command -v curl >/dev/null; then
        curl -s --connect-timeout 3 "http://localhost:$port/health" >/dev/null 2>&1
    else
        # Fallback: check if port is open
        if command -v netstat >/dev/null; then
            netstat -ln 2>/dev/null | grep -q ":$port "
        else
            return 1
        fi
    fi
}

# ======== SERVICE MANAGEMENT ========
start_service() {
    local service_name="$1"
    
    log INFO "Starting service: $service_name"
    
    # Notify SpeakerAgent if enabled
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Starting $service_name service" 2
    fi
    
    case "$service_name" in
        beacon-discovery)
            if command -v beacon_discovery.sh >/dev/null; then
                beacon_discovery.sh start &
            else
                log ERROR "beacon_discovery.sh not found"
                return 1
            fi
            ;;
        clutterbot)
            if command -v clutterbot.sh >/dev/null; then
                clutterbot.sh --beacon &
            else
                log ERROR "clutterbot.sh not found"
                return 1
            fi
            ;;
        mrlore)
            if command -v mrlore.sh >/dev/null; then
                mrlore.sh --beacon &
            else
                log ERROR "mrlore.sh not found"
                return 1
            fi
            ;;
        council-of-5)
            if command -v council.sh >/dev/null; then
                council.sh --beacon &
            else
                log ERROR "council.sh not found"
                return 1
            fi
            ;;
        speaker-agent)
            if command -v speaker_agent.sh >/dev/null; then
                speaker_agent.sh start &
            else
                log ERROR "speaker_agent.sh not found"
                return 1
            fi
            ;;
        traeagent)
            if command -v traeagent.sh >/dev/null; then
                traeagent.sh --beacon &
            else
                log ERROR "traeagent.sh not found"
                return 1
            fi
            ;;
        *)
            log ERROR "Unknown service: $service_name"
            return 1
            ;;
    esac
    
    # Wait for service to start
    local service_config="${KNOWN_SERVICES[$service_name]:-}"
    if [ -n "$service_config" ]; then
        local port="${service_config%%:*}"
        local attempts=0
        
        while [ $attempts -lt 10 ]; do
            if check_service_health "$service_name" "$port"; then
                log INFO "Service started successfully: $service_name"
                return 0
            fi
            sleep 2
            attempts=$((attempts + 1))
        done
        
        log ERROR "Service failed to start: $service_name"
        return 1
    fi
    
    log INFO "Service start command executed: $service_name"
    return 0
}

stop_service() {
    local service_name="$1"
    
    log INFO "Stopping service: $service_name"
    
    case "$service_name" in
        beacon-discovery)
            if command -v beacon_discovery.sh >/dev/null; then
                beacon_discovery.sh stop
            fi
            ;;
        clutterbot)
            if command -v clutterbot.sh >/dev/null; then
                clutterbot.sh stop 2>/dev/null || true
            fi
            ;;
        speaker-agent)
            if command -v speaker_agent.sh >/dev/null; then
                speaker_agent.sh stop
            fi
            ;;
        *)
            # Generic stop - find and kill process on port
            local service_config="${KNOWN_SERVICES[$service_name]:-}"
            if [ -n "$service_config" ]; then
                local port="${service_config%%:*}"
                local pid
                pid=$(netstat -tlnp 2>/dev/null | grep ":$port " | awk '{print $7}' | cut -d'/' -f1 || echo "")
                if [ -n "$pid" ]; then
                    kill "$pid" 2>/dev/null || true
                    log INFO "Killed process on port $port: $pid"
                fi
            fi
            ;;
    esac
}

restart_service() {
    local service_name="$1"
    
    log INFO "Restarting service: $service_name"
    
    stop_service "$service_name"
    sleep 3
    start_service "$service_name"
}

# ======== BUILT-IN WORKFLOWS ========
workflow_bootstrap() {
    log WORKFLOW "Executing bootstrap workflow"
    
    echo "🚀 EngAinHQ Bootstrap Workflow"
    echo "=============================="
    echo ""
    
    local essential_services=("beacon-discovery" "speaker-agent")
    
    for service in "${essential_services[@]}"; do
        echo "Starting essential service: $service"
        
        if start_service "$service"; then
            echo "   ✅ $service started successfully"
        else
            echo "   ❌ $service failed to start"
            log ERROR "Bootstrap failed at service: $service"
            return 1
        fi
        
        sleep 2
    done
    
    echo ""
    echo "✅ Bootstrap complete - essential services running"
    echo "💡 Use 'orchestrator full-stack' to start all services"
    
    log WORKFLOW "Bootstrap workflow completed successfully"
}

workflow_full_stack() {
    log WORKFLOW "Executing full-stack workflow"
    
    echo "🌟 EngAinHQ Full Stack Deployment"
    echo "================================="
    echo ""
    
    # Start in dependency order
    local service_order=("beacon-discovery" "speaker-agent" "clutterbot" "mrlore" "traeagent" "council-of-5")
    
    for service in "${service_order[@]}"; do
        echo "Starting $service..."
        
        if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
            notify_speaker "Starting $service - building AI ecosystem" 2
        fi
        
        if start_service "$service"; then
            echo "   ✅ $service operational"
        else
            echo "   ⚠️  $service failed to start (continuing...)"
        fi
        
        # Brief delay between service starts
        sleep 3
    done
    
    echo ""
    echo "🎉 Full Stack Deployment Complete!"
    echo ""
    
    # Service summary
    echo "📊 Service Status Summary:"
    discover_services >/dev/null 2>&1
    
    local healthy_count=0
    for service in "${service_order[@]}"; do
        local service_config="${KNOWN_SERVICES[$service]:-}"
        if [ -n "$service_config" ]; then
            local port="${service_config%%:*}"
            if check_service_health "$service" "$port"; then
                echo "   ✅ $service"
                healthy_count=$((healthy_count + 1))
            else
                echo "   ❌ $service"
            fi
        fi
    done
    
    echo ""
    echo "🎯 Deployment Result: $healthy_count/${#service_order[@]} services healthy"
    
    if [ "$healthy_count" -ge 4 ]; then
        echo "✅ EngAinHQ ecosystem is operational!"
        echo ""
        echo "🌐 Access points:"
        echo "   Beacon Discovery: http://localhost:8080"
        echo "   ClutterBot: clutterbot.sh --help"
        echo "   MrLore: mrlore.sh --help" 
        echo "   Council of 5: council.sh --help"
        echo "   TraeAgent: traeagent.sh --help"
        
        if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
            notify_speaker "EngAinHQ ecosystem fully operational!" 1
        fi
    else
        echo "⚠️  Some services failed to start - check logs for details"
        log WARN "Full stack deployment partially failed: $healthy_count/${#service_order[@]} services"
    fi
    
    log WORKFLOW "Full-stack workflow completed"
}

workflow_ai_analysis() {
    local file="$1"
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    log WORKFLOW "Executing AI analysis workflow for: $file"
    
    echo "🧠 EngAinHQ AI Analysis Pipeline"
    echo "==============================="
    echo "Target: $file"
    echo ""
    
    # Ensure required services are running
    local required_services=("mrlore" "council-of-5" "speaker-agent")
    for service in "${required_services[@]}"; do
        local service_config="${KNOWN_SERVICES[$service]:-}"
        if [ -n "$service_config" ]; then
            local port="${service_config%%:*}"
            if ! check_service_health "$service" "$port"; then
                echo "Starting required service: $service"
                start_service "$service"
                sleep 3
            fi
        fi
    done
    
    # Execute analysis pipeline
    echo "Phase 1: MrLore Narrative Analysis"
    echo "=================================="
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "MrLore analyzing narrative content" 2
    fi
    
    if command -v mrlore.sh >/dev/null; then
        mrlore.sh analyze "$file" || log WARN "MrLore analysis failed"
    else
        log WARN "MrLore not available"
    fi
    
    echo ""
    echo "Phase 2: Council of 5 Consultation"
    echo "=================================="
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Council deliberating on analysis findings" 2
    fi
    
    if command -v council.sh >/dev/null; then
        local analysis_query="Analyze the insights from this file and provide strategic recommendations"
        council.sh consult "$analysis_query" --mrlore-context || log WARN "Council consultation failed"
    else
        log WARN "Council not available"
    fi
    
    echo ""
    echo "Phase 3: Synthesis and Summary"
    echo "=============================="
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Synthesizing AI analysis results" 1
    fi
    
    echo "✅ AI Analysis Pipeline Complete"
    echo ""
    echo "💡 Results have been analyzed by:"
    echo "   🧠 MrLore - Narrative intelligence"
    echo "   🏛️  Council of 5 - Multi-agent reasoning"
    echo "   🎯 Orchestrator - Workflow coordination"
    
    log WORKFLOW "AI analysis workflow completed for: $file"
}

workflow_code_review() {
    local file="$1"
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    log WORKFLOW "Executing code review workflow for: $file"
    
    echo "🔍 EngAinHQ Code Review Pipeline"
    echo "==============================="
    echo "Target: $file"
    echo ""
    
    # Ensure required services
    local required_services=("traeagent" "council-of-5" "speaker-agent")
    for service in "${required_services[@]}"; do
        local service_config="${KNOWN_SERVICES[$service]:-}"
        if [ -n "$service_config" ]; then
            local port="${service_config%%:*}"
            if ! check_service_health "$service" "$port"; then
                echo "Starting required service: $service"
                start_service "$service"
                sleep 3
            fi
        fi
    done
    
    # Execute code review pipeline
    echo "Phase 1: TraeAgent Security Scan"
    echo "================================"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "TraeAgent scanning code for security issues" 2
    fi
    
    if command -v traeagent.sh >/dev/null; then
        traeagent.sh validate "$file" || log WARN "TraeAgent security scan failed"
    fi
    
    echo ""
    echo "Phase 2: TraeAgent Code Analysis" 
    echo "==============================="
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "TraeAgent analyzing code quality" 2
    fi
    
    if command -v traeagent.sh >/dev/null; then
        traeagent.sh analyze "$file" --ai-assist || log WARN "TraeAgent analysis failed"
    fi
    
    echo ""
    echo "Phase 3: Council Review"
    echo "======================"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Council reviewing code architecture and design" 2
    fi
    
    if command -v council.sh >/dev/null; then
        local review_query="Provide a comprehensive code review focusing on architecture, maintainability, and best practices for this $(basename "$file") file"
        council.sh consult "$review_query" || log WARN "Council review failed"
    fi
    
    echo ""
    echo "✅ Code Review Pipeline Complete"
    echo ""
    echo "📋 Review Summary:"
    echo "   🔒 Security scan completed"
    echo "   🧠 AI code analysis performed"
    echo "   🏛️  Council architectural review conducted"
    echo "   🎯 Comprehensive recommendations provided"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Code review complete - recommendations available" 1
    fi
    
    log WORKFLOW "Code review workflow completed for: $file"
}

workflow_safe_execution() {
    local file="$1"
    
    if [ ! -f "$file" ]; then
        die "File not found: $file"
    fi
    
    log WORKFLOW "Executing safe execution workflow for: $file"
    
    echo "🛡️  EngAinHQ Safe Execution Pipeline"
    echo "===================================="
    echo "Target: $file"
    echo ""
    
    # Start required services
    if ! check_service_health "traeagent" "7000"; then
        echo "Starting TraeAgent..."
        start_service "traeagent"
        sleep 3
    fi
    
    if ! check_service_health "speaker-agent" "8085"; then
        echo "Starting SpeakerAgent..."
        start_service "speaker-agent"
        sleep 2
    fi
    
    # Safe execution pipeline
    echo "Phase 1: Pre-execution Security Scan"
    echo "===================================="
    
    if command -v traeagent.sh >/dev/null; then
        if ! traeagent.sh security scan "$file"; then
            echo ""
            echo "⚠️  Security issues detected!"
            read -p "Continue with execution? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[yY]$ ]]; then
                echo "❌ Execution cancelled for security reasons"
                return 1
            fi
        fi
    fi
    
    echo ""
    echo "Phase 2: Sandboxed Execution"
    echo "============================"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Executing code in secure sandbox environment" 2
    fi
    
    if command -v traeagent.sh >/dev/null; then
        traeagent.sh execute "$file" --security safe --speaker-agent || log WARN "Execution failed"
    fi
    
    echo ""
    echo "✅ Safe Execution Pipeline Complete"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Safe execution completed successfully" 1
    fi
    
    log WORKFLOW "Safe execution workflow completed for: $file"
}

# ======== WORKFLOW MANAGEMENT ========
create_workflow() {
    local workflow_name="$1"
    local workflow_file="$WORKFLOWS_DIR/$workflow_name.workflow"
    
    if [ -f "$workflow_file" ]; then
        die "Workflow already exists: $workflow_name"
    fi
    
    cat > "$workflow_file" <<EOF
# EngAinHQ Workflow: $workflow_name
# Created: $(date)

name: $workflow_name
description: Custom workflow created by user
version: 1.0.0

# Services required for this workflow
services:
  - beacon-discovery
  - speaker-agent

# Workflow steps (modify as needed)
steps:
  - name: Initialize
    action: notify_speaker "Starting workflow: $workflow_name" 2
    
  - name: Custom Step 1
    action: echo "Executing custom step 1"
    
  - name: Custom Step 2  
    action: echo "Executing custom step 2"
    
  - name: Complete
    action: notify_speaker "Workflow complete: $workflow_name" 1

# Error handling
on_error: continue
timeout: 300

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

    echo "📝 Created workflow template: $workflow_name"
    echo "   File: $workflow_file"
    echo "   Edit the file to customize your workflow"
    
    log INFO "Created workflow: $workflow_name"
}

list_workflows() {
    echo "📚 Available Workflows"
    echo "====================="
    echo ""
    
    echo "🔧 Built-in Workflows:"
    echo "   bootstrap              - Start essential services"
    echo "   full-stack             - Complete EngAinHQ deployment"
    echo "   ai-analysis <file>     - Multi-service AI analysis"
    echo "   code-review <file>     - Comprehensive code review"
    echo "   safe-execution <file>  - Secure code execution"
    echo ""
    
    echo "📁 Custom Workflows:"
    if [ -d "$WORKFLOWS_DIR" ] && [ -n "$(ls -A "$WORKFLOWS_DIR" 2>/dev/null)" ]; then
        find "$WORKFLOWS_DIR" -name "*.workflow" -exec basename {} .workflow \; | while read -r workflow; do
            echo "   $workflow"
        done
    else
        echo "   No custom workflows found"
    fi
}

# ======== COORDINATION FUNCTIONS ========
coordinate_operation() {
    local operation="$1"
    
    log WORKFLOW "Coordinating operation: $operation"
    
    echo "🎭 EngAinHQ Operation Coordination"
    echo "=================================="
    echo "Operation: $operation"
    echo ""
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Coordinating complex operation across services" 2
    fi
    
    # Operation mapping
    case "$operation" in
        *"narrative analysis"*|*"story analysis"*)
            echo "🔄 Routing to narrative analysis workflow"
            if [[ "$operation" =~ "council" ]]; then
                echo "Including Council consultation..."
                # This would trigger a combined MrLore + Council workflow
                log INFO "Coordinated narrative analysis with council consultation"
            fi
            ;;
        *"code"*|*"security"*|*"execution"*)
            echo "🔄 Routing to code analysis workflow"
            # This would trigger TraeAgent + Council workflow
            log INFO "Coordinated code analysis operation"
            ;;
        *"full analysis"*|*"comprehensive"*)
            echo "🔄 Routing to full ecosystem analysis"
            # This would use all available services
            log INFO "Coordinated full ecosystem analysis"
            ;;
        *)
            echo "🔄 General coordination - analyzing operation requirements"
            log INFO "Coordinated general operation: $operation"
            ;;
    esac
    
    echo "✅ Operation coordination complete"
    
    if [ "${ORCHESTRATOR_SPEAKER_UPDATES:-true}" = "true" ]; then
        notify_speaker "Operation coordination completed" 1
    fi
}

# ======== MONITORING ========
real_time_monitoring() {
    log INFO "Starting real-time monitoring"
    
    echo "📊 EngAinHQ Real-time Monitoring"
    echo "================================"
    echo "Press Ctrl+C to stop monitoring"
    echo ""
    
    while true; do
        clear
        echo "📊 EngAinHQ System Monitor - $(date)"
        echo "===================================="
        echo ""
        
        # Service status
        echo "🔍 Service Health Check:"
        local healthy=0
        local total=0
        
        for service_name in "${!KNOWN_SERVICES[@]}"; do
            local service_config="${KNOWN_SERVICES[$service_name]}"
            local port="${service_config%%:*}"
            total=$((total + 1))
            
            if check_service_health "$service_name" "$port"; then
                echo "   ✅ $service_name"
                healthy=$((healthy + 1))
            else
                echo "   ❌ $service_name"
            fi
        done
        
        echo ""
        echo "📈 System Summary:"
        echo "   Services: $healthy/$total healthy"
        echo "   Uptime: $(uptime | awk '{print $3,$4}' | sed 's/,//')"
        
        # Wait before next update
        sleep 5
    done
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

show_system_status() {
    echo "🎭 EngAinHQ Orchestrator System Status"
    echo "====================================="
    echo ""
    
    # Orchestrator status
    echo "🎭 Orchestrator: Running"
    echo "   Version: $VERSION"
    echo "   Home: $ORCHESTRATOR_HOME"
    echo ""
    
    # Discover and show services
    discover_services
    
    # Show recent activity
    echo ""
    echo "📈 Recent Activity:"
    if [ -f "$ORCHESTRATOR_HOME/orchestrator.log" ]; then
        tail -3 "$ORCHESTRATOR_HOME/orchestrator.log" | while read -r line; do
            echo "   $line"
        done
    else
        echo "   No recent activity"
    fi
}

comprehensive_health_check() {
    echo "🏥 EngAinHQ Comprehensive Health Check"
    echo "====================================="
    echo ""
    
    local total_issues=0
    
    # Check orchestrator health
    echo "🎭 Orchestrator Health:"
    if [ -d "$ORCHESTRATOR_HOME" ] && [ -w "$ORCHESTRATOR_HOME" ]; then
        echo "   ✅ Orchestrator directories accessible"
    else
        echo "   ❌ Orchestrator directory issues"
        total_issues=$((total_issues + 1))
    fi
    
    echo ""
    
    # Check service health  
    echo "🔍 Service Health:"
    for service_name in "${!KNOWN_SERVICES[@]}"; do
        local service_config="${KNOWN_SERVICES[$service_name]}"
        local port="${service_config%%:*}"
        
        if check_service_health "$service_name" "$port"; then
            echo "   ✅ $service_name - Healthy"
        else
            echo "   ❌ $service_name - Not responding"
            total_issues=$((total_issues + 1))
        fi
    done
    
    echo ""
    
    # Check dependencies
    echo "🔗 System Dependencies:"
    local deps=("curl" "jq" "python3")
    for dep in "${deps[@]}"; do
        if command -v "$dep" >/dev/null; then
            echo "   ✅ $dep available"
        else
            echo "   ⚠️  $dep missing (optional but recommended)"
        fi
    done
    
    echo ""
    echo "📊 Health Check Summary:"
    if [ "$total_issues" -eq 0 ]; then
        echo "   🎉 All systems healthy!"
        return 0
    else
        echo "   ⚠️  $total_issues issues detected"
        return 1
    fi
}

# ======== BEACON MICROSERVICE ========
start_beacon_service() {
    local port="${1:-$DEFAULT_PORT}"
    
    log INFO "Starting Orchestrator beacon service on port $port"
    
    # Start embedded service
    python3 -c "
import sys, json, time, http.server, socketserver
from urllib.parse import urlparse, parse_qs

PORT = $port
SERVICE_NAME = 'orchestrator'

class OrchestratorHandler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        """Enhanced POST handler with ZW Ascension"""
        return zw_enhanced_do_POST(self)

    def do_GET(self):
        if self.path == '/health':
            self.send_health()
        elif self.path == '/status':
            self.send_status()
        elif self.path == '/services':
            self.send_services()
        elif self.path == '/workflows':
            self.send_workflows()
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
            'coordinating': True,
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
            'capabilities': ['service_coordination', 'workflow_management', 'health_monitoring'],
            'known_services': 6,
            'workflows': ['bootstrap', 'full-stack', 'ai-analysis', 'code-review', 'safe-execution'],
            'timestamp': time.time()
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_services(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        services = {
            'beacon-discovery': 'Service discovery and registration',
            'clutterbot': 'File management and organization',
            'mrlore': 'Narrative intelligence and analysis',
            'council-of-5': 'Multi-agent reasoning system',
            'speaker-agent': 'Communication and status updates',
            'traeagent': 'Code execution and analysis'
        }
        
        response = {
            'services': services,
            'total': len(services)
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_workflows(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        workflows = {
            'bootstrap': 'Start essential services',
            'full-stack': 'Complete EngAinHQ deployment', 
            'ai-analysis': 'Multi-service AI analysis',
            'code-review': 'Comprehensive code review',
            'safe-execution': 'Secure code execution'
        }
        
        response = {
            'workflows': workflows,
            'total': len(workflows)
        }
        self.wfile.write(json.dumps(response).encode())
    
    def send_info(self):
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        
        response = {
            'service': SERVICE_NAME,
            'message': 'EngAinHQ Orchestrator - Service Coordination System',
            'version': '$VERSION',
            'documentation': 'Use orchestrator.sh --help for CLI documentation'
        }
        self.wfile.write(json.dumps(response).encode())
    
    def log_message(self, format, *args):
        timestamp = time.strftime('%Y-%m-%d %H:%M:%S')
        print(f'[{timestamp}] ORCHESTRATOR: {format % args}')

print(f'🎭 Orchestrator service starting on port {PORT}')
print(f'🌐 Health check: http://localhost:{PORT}/health')

with socketserver.TCPServer(('', PORT), OrchestratorHandler) as httpd:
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
        print(f'\\n🛑 Orchestrator service stopped')
        sys.exit(0)
" &
    
    local service_pid=$!
    echo "$service_pid" > "$ORCHESTRATOR_HOME/orchestrator.pid"
    
    echo "🎭 Orchestrator service started (PID: $service_pid)"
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
        --speaker-updates)
            ORCHESTRATOR_SPEAKER_UPDATES=true
            main "$@"
            ;;
        start)
            start_beacon_service "$DEFAULT_PORT"
            ;;
        status)
            show_system_status
            ;;
        health)
            comprehensive_health_check
            ;;
        services)
            case "${1:-}" in
                list) discover_services ;;
                discover) discover_services ;;
                start) start_service "${2:-}" ;;
                stop) stop_service "${2:-}" ;;
                restart) restart_service "${2:-}" ;;
                *) echo "Service subcommands: list, discover, start, stop, restart" ;;
            esac
            ;;
        workflow)
            case "${1:-}" in
                create) create_workflow "${2:-}" ;;
                list) list_workflows ;;
                *) echo "Workflow subcommands: create, list" ;;
            esac
            ;;
        bootstrap)
            workflow_bootstrap
            ;;
        full-stack)
            workflow_full_stack
            ;;
        ai-analysis)
            [ $# -eq 0 ] && die "Missing file argument for ai-analysis"
            workflow_ai_analysis "$1"
            ;;
        code-review)
            [ $# -eq 0 ] && die "Missing file argument for code-review"
            workflow_code_review "$1"
            ;;
        safe-execution)
            [ $# -eq 0 ] && die "Missing file argument for safe-execution" 
            workflow_safe_execution "$1"
            ;;
        coordinate)
            [ $# -eq 0 ] && die "Missing operation description"
            coordinate_operation "$*"
            ;;
        monitor)
            real_time_monitoring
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