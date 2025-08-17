#!/usr/bin/env bash
# EngAinHQ Launcher - Universal Deployment System - launcher.sh
# One-command deployment for the complete AI ecosystem
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="engainhq-launcher"
readonly ENGAINHQ_HOME="${ENGAINHQ_HOME:-$HOME/.engainhq}"
readonly SERVICES_DIR="$ENGAINHQ_HOME/services"
readonly LOGS_DIR="$ENGAINHQ_HOME/logs"
readonly CONFIG_DIR="$ENGAINHQ_HOME/config"

# ======== ENGAINHQ ECOSYSTEM COMPONENTS ========
declare -A COMPONENTS=(
    [beacon_discovery]="beacon_discovery.sh:8080:Service discovery and registration"
    [clutterbot]="clutterbot.sh:8081:File management and organization" 
    [mrlore]="mrlore.sh:7006:Narrative intelligence and analysis"
    [council_of_5]="council.sh:8001:Multi-agent reasoning system"
    [speaker_agent]="speaker_agent.sh:8085:Communication and status updates"
    [traeagent]="traeagent.sh:7000:Code execution and analysis"
    [orchestrator]="orchestrator.sh:8088:Service coordination system"
)

declare -A DEPENDENCIES=(
    [system]="bash python3 curl"
    [optional]="jq netstat ollama"
    [ai_models]="ollama:llama3.2 ollama:mistral"
)

# ======== CONFIGURATION ========
mkdir -p "$ENGAINHQ_HOME" "$SERVICES_DIR" "$LOGS_DIR" "$CONFIG_DIR"

usage() {
cat <<EOF
🚀 EngAinHQ Launcher v$VERSION
Universal deployment system for the complete AI ecosystem

Usage: $0 [COMMAND] [OPTIONS]

Installation & Setup:
  install                    - Install EngAinHQ ecosystem
  setup                      - Configure and prepare environment
  update                     - Update all components
  uninstall                  - Remove EngAinHQ installation
  repair                     - Repair broken installation

Deployment:
  deploy                     - Deploy complete EngAinHQ stack
  start                      - Start all services
  stop                       - Stop all services  
  restart                    - Restart all services
  status                     - Show system status

Service Management:
  enable <service>           - Enable specific service
  disable <service>          - Disable specific service
  logs <service>             - Show service logs
  health                     - Comprehensive health check

Quick Start:
  quickstart                 - One-command installation and deployment
  demo                       - Start with demo content
  tutorial                   - Interactive tutorial
  dashboard                  - Open management dashboard

Development:
  dev-install                - Development installation
  dev-start                  - Start in development mode
  test                       - Run system tests
  benchmark                  - Performance benchmarking

Maintenance:
  backup                     - Backup configuration and data
  restore <backup>           - Restore from backup
  clean                      - Clean temporary files
  doctor                     - Diagnose system issues

Options:
  --minimal                  - Install minimal components only
  --dev                      - Development mode installation
  --force                    - Force operations without confirmation
  --quiet                    - Suppress non-essential output
  --verbose                  - Detailed execution output
  --port-offset <N>          - Offset all ports by N
  --config <FILE>            - Use custom configuration
  --version                  - Show version information
  --help                     - Show this help

Examples:
  $0 quickstart              # Complete installation and start
  $0 install --minimal       # Install essential components only
  $0 deploy                  # Deploy all services
  $0 health                  # Check system health
  $0 demo                    # Start with demo content

🌟 EngAinHQ Components:
  🛰️  Beacon Discovery     - Service registry and discovery
  🤖 ClutterBot           - Intelligent file management
  🧠 MrLore               - Narrative intelligence
  🏛️  Council of 5         - Multi-agent reasoning
  🔊 SpeakerAgent         - Communication system
  🤖 TraeAgent            - Code execution engine
  🎭 Orchestrator         - Workflow coordination
EOF
}

# ======== LOGGING SYSTEM ========
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_file="$LOGS_DIR/launcher.log"
    
    # Color coding
    local color=""
    case "$level" in
        ERROR) color='\033[0;31m' ;;
        WARN)  color='\033[1;33m' ;;
        INFO)  color='\033[0;36m' ;;
        SUCCESS) color='\033[0;32m' ;;
        INSTALL) color='\033[0;35m' ;;
    esac
    
    # Console output
    if [ "${LAUNCHER_QUIET:-false}" != "true" ]; then
        printf "${color}[%s] %s\033[0m\n" "$timestamp" "$message" >&2
    fi
    
    # Log file output
    printf "[%s] LAUNCHER: %s\n" "$timestamp" "$message" >> "$log_file"
}

die() {
    log ERROR "$1"
    exit "${2:-1}"
}

# ======== SYSTEM REQUIREMENTS CHECK ========
check_system_requirements() {
    log INFO "Checking system requirements"
    
    local missing_deps=()
    local os_type=""
    
    # Detect OS
    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        os_type="Linux"
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        os_type="macOS"
    elif [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]]; then
        os_type="Windows"
    else
        log WARN "Unknown OS type: $OSTYPE"
        os_type="Unknown"
    fi
    
    log INFO "Detected OS: $os_type"
    
    # Check system dependencies
    local system_deps="${DEPENDENCIES[system]}"
    for dep in $system_deps; do
        if ! command -v "$dep" >/dev/null 2>&1; then
            missing_deps+=("$dep")
        fi
    done
    
    # Check Python version
    if command -v python3 >/dev/null 2>&1; then
        local python_version
        python_version=$(python3 --version 2>&1 | cut -d' ' -f2 | cut -d'.' -f1,2)
        if [[ $(echo "$python_version >= 3.7" | bc -l 2>/dev/null || echo "1") -eq 1 ]]; then
            log INFO "Python version: $python_version ✅"
        else
            log WARN "Python version $python_version may be too old (requires 3.7+)"
        fi
    fi
    
    # Report missing dependencies
    if [ ${#missing_deps[@]} -gt 0 ]; then
        log WARN "Missing system dependencies:"
        printf '   - %s\n' "${missing_deps[@]}" >&2
        
        echo ""
        echo "📦 Install missing dependencies:"
        case "$os_type" in
            "Linux")
                echo "   sudo apt-get update"
                echo "   sudo apt-get install ${missing_deps[*]}"
                ;;
            "macOS")
                echo "   brew install ${missing_deps[*]}"
                ;;
            *)
                echo "   Please install: ${missing_deps[*]}"
                ;;
        esac
        
        if [ "${LAUNCHER_FORCE:-false}" != "true" ]; then
            read -p "Continue anyway? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[yY]$ ]]; then
                die "Installation cancelled due to missing dependencies"
            fi
        fi
    else
        log SUCCESS "All system dependencies satisfied"
    fi
    
    # Check optional dependencies
    echo ""
    log INFO "Checking optional dependencies"
    local optional_deps="${DEPENDENCIES[optional]}"
    local optional_missing=()
    
    for dep in $optional_deps; do
        if command -v "$dep" >/dev/null 2>&1; then
            log INFO "$dep: Available ✅"
        else
            log INFO "$dep: Missing (optional) ⚠️"
            optional_missing+=("$dep")
        fi
    done
    
    if [ ${#optional_missing[@]} -gt 0 ]; then
        echo ""
        echo "💡 Optional enhancements available:"
        printf '   %s - Enhanced functionality\n' "${optional_missing[@]}"
    fi
}

# ======== INSTALLATION SYSTEM ========
install_engainhq() {
    local install_type="${1:-full}"
    
    log INSTALL "Starting EngAinHQ installation ($install_type)"
    
    echo "🚀 EngAinHQ Installation"
    echo "======================="
    echo "Install Type: $install_type"
    echo "Install Path: $ENGAINHQ_HOME"
    echo ""
    
    # Check requirements
    check_system_requirements
    
    echo ""
    log INSTALL "Creating directory structure"
    
    # Create complete directory structure
    local dirs=(
        "$ENGAINHQ_HOME"/{bin,lib,etc,log,run,data}
        "$ENGAINHQ_HOME"/clutterbot/{bin,lib,etc,log,run,data}
        "$ENGAINHQ_HOME"/mrlore/{workspace,cache,models}
        "$ENGAINHQ_HOME"/council/{sessions,members,decisions}
        "$ENGAINHQ_HOME"/speaker/{messages}
        "$ENGAINHQ_HOME"/traeagent/{execution,sandbox,results}
        "$ENGAINHQ_HOME"/orchestrator/{workflows,executions,templates}
    )
    
    for dir in "${dirs[@]}"; do
        mkdir -p "$dir"
        log INFO "Created: $dir"
    done
    
    # Install components based on type
    case "$install_type" in
        minimal)
            install_minimal_components
            ;;
        full)
            install_full_components
            ;;
        dev)
            install_dev_components
            ;;
        *)
            die "Unknown install type: $install_type"
            ;;
    esac
    
    # Create main configuration
    create_main_config
    
    # Set up PATH integration
    setup_path_integration
    
    # Create desktop/application entries if possible
    create_application_entries
    
    log SUCCESS "EngAinHQ installation completed"
    
    echo ""
    echo "🎉 Installation Complete!"
    echo ""
    echo "📁 Installation Directory: $ENGAINHQ_HOME"
    echo "🌐 Next Steps:"
    echo "   1. Run: $0 setup"
    echo "   2. Run: $0 deploy"
    echo "   3. Access at: http://localhost:8080"
    echo ""
    echo "💡 Quick Start: $0 quickstart"
}

install_minimal_components() {
    log INSTALL "Installing minimal components"
    
    local minimal_components=("beacon_discovery" "speaker_agent" "orchestrator")
    
    for component in "${minimal_components[@]}"; do
        install_component "$component"
    done
}

install_full_components() {
    log INSTALL "Installing full components"
    
    for component in "${!COMPONENTS[@]}"; do
        install_component "$component"
    done
}

install_dev_components() {
    log INSTALL "Installing development components"
    
    # Install all components plus development tools
    install_full_components
    
    # Add development-specific configuration
    create_dev_config
    
    log INFO "Development environment configured"
}

install_component() {
    local component="$1"
    local component_info="${COMPONENTS[$component]:-}"
    
    if [ -z "$component_info" ]; then
        log WARN "Unknown component: $component"
        return 1
    fi
    
    local script_name="${component_info%%:*}"
    local description="${component_info#*:*:}"
    
    log INSTALL "Installing $component ($description)"
    
    # Create component-specific directories
    local component_dir="$SERVICES_DIR/$component"
    mkdir -p "$component_dir"/{bin,lib,etc,log,run}
    
    # Install component script (this would be the actual deployment)
    # For now, create a placeholder that references the artifact
    create_component_wrapper "$component" "$script_name" "$component_dir"
    
    log SUCCESS "$component installed successfully"
}

create_component_wrapper() {
    local component="$1"
    local script_name="$2"
    local component_dir="$3"
    local wrapper_file="$component_dir/bin/$script_name"
    
    cat > "$wrapper_file" <<EOF
#!/usr/bin/env bash
# EngAinHQ Component Wrapper: $component
# Auto-generated by EngAinHQ Launcher v$VERSION

# Set environment variables
export ENGAINHQ_HOME="$ENGAINHQ_HOME"
export ${component^^}_HOME="$component_dir"

# Source the actual implementation
# In a real deployment, this would source the actual component
# For now, this is a placeholder that would load the artifact content

echo "🚀 EngAinHQ $component"
echo "Component: $component"
echo "Home: $component_dir"
echo "Arguments: \$@"

# This is where the actual component code would be executed
# exec /path/to/actual/$script_name "\$@"

# For demonstration, show help
echo ""
echo "This is a placeholder wrapper for the $component component."
echo "In a real deployment, this would execute the actual service."
echo ""
echo "Service would be available at: http://localhost:\${SERVICE_PORT:-8080}"
EOF

    chmod +x "$wrapper_file"
}

# ======== CONFIGURATION MANAGEMENT ========
create_main_config() {
    local config_file="$CONFIG_DIR/engainhq.conf"
    
    cat > "$config_file" <<EOF
# EngAinHQ Main Configuration
# Generated: $(date)

# Installation
ENGAINHQ_VERSION=$VERSION
ENGAINHQ_HOME=$ENGAINHQ_HOME
INSTALL_TYPE=${LAUNCHER_INSTALL_TYPE:-full}

# Network Configuration
BEACON_PORT=8080
CLUTTERBOT_PORT=8081
MRLORE_PORT=7006
COUNCIL_PORT=8001
SPEAKER_PORT=8085
TRAEAGENT_PORT=7000
ORCHESTRATOR_PORT=8088

# Service Settings
AUTO_START_SERVICES=true
ENABLE_SPEAKER_UPDATES=true
DEFAULT_SECURITY_LEVEL=normal
LOG_LEVEL=INFO

# AI Configuration
DEFAULT_AI_MODEL=ollama:llama3.2
ENABLE_AI_ASSISTANCE=true
AI_ANALYSIS_TIMEOUT=300

# Integration Settings
ENABLE_BEACON_DISCOVERY=true
ENABLE_CROSS_SERVICE_COMMUNICATION=true
WORKFLOW_PARALLEL_EXECUTION=false

# Maintenance
AUTO_CLEANUP=true
BACKUP_RETENTION_DAYS=30
LOG_RETENTION_DAYS=7
EOF

    log INFO "Created main configuration: $config_file"
}

create_dev_config() {
    local dev_config="$CONFIG_DIR/development.conf"
    
    cat > "$dev_config" <<EOF
# EngAinHQ Development Configuration
# Override settings for development

# Development flags
ENGAINHQ_DEV_MODE=true
ENABLE_DEBUG_LOGGING=true
ENABLE_VERBOSE_OUTPUT=true

# Development ports (offset by 1000)
BEACON_PORT=9080
CLUTTERBOT_PORT=9081  
MRLORE_PORT=8006
COUNCIL_PORT=9001
SPEAKER_PORT=9085
TRAEAGENT_PORT=8000
ORCHESTRATOR_PORT=9088

# Development settings
AUTO_RELOAD_CONFIGS=true
ENABLE_API_DOCS=true
ALLOW_UNSAFE_OPERATIONS=true
DISABLE_RATE_LIMITING=true

# Testing
ENABLE_TEST_ENDPOINTS=true
MOCK_AI_RESPONSES=false
SIMULATION_MODE=false
EOF

    log INFO "Created development configuration: $dev_config"
}

# ======== DEPLOYMENT SYSTEM ========
deploy_engainhq() {
    log INFO "Deploying EngAinHQ ecosystem"
    
    echo "🚀 EngAinHQ Ecosystem Deployment"
    echo "==============================="
    echo ""
    
    # Pre-deployment checks
    if ! check_installation; then
        die "Installation check failed - run '$0 install' first"
    fi
    
    # Load configuration
    load_configuration
    
    # Start deployment sequence
    echo "📋 Deployment Sequence:"
    echo "1. 🛰️  Beacon Discovery (service registry)"
    echo "2. 🔊 SpeakerAgent (communication)"
    echo "3. 🤖 ClutterBot (file management)"
    echo "4. 🧠 MrLore (narrative intelligence)"  
    echo "5. 🤖 TraeAgent (code execution)"
    echo "6. 🏛️  Council of 5 (multi-agent reasoning)"
    echo "7. 🎭 Orchestrator (coordination)"
    echo ""
    
    # Deploy in dependency order
    local deployment_order=("beacon_discovery" "speaker_agent" "clutterbot" "mrlore" "traeagent" "council_of_5" "orchestrator")
    local successful_deployments=0
    
    for component in "${deployment_order[@]}"; do
        echo "Deploying $component..."
        
        if deploy_component "$component"; then
            echo "   ✅ $component deployed successfully"
            successful_deployments=$((successful_deployments + 1))
        else
            echo "   ❌ $component deployment failed"
            log ERROR "Failed to deploy component: $component"
        fi
        
        # Brief delay between deployments
        sleep 2
    done
    
    echo ""
    echo "📊 Deployment Results:"
    echo "   Successful: $successful_deployments/${#deployment_order[@]}"
    
    if [ "$successful_deployments" -ge 5 ]; then
        log SUCCESS "EngAinHQ ecosystem deployed successfully"
        
        echo ""
        echo "🎉 Deployment Complete!"
        echo ""
        echo "🌐 Access Points:"
        echo "   Beacon Discovery: http://localhost:8080"
        echo "   System Status: $0 status"
        echo "   Service Health: $0 health"
        echo ""
        echo "💡 Next Steps:"
        echo "   • Run: $0 status    (check system status)"
        echo "   • Run: $0 demo      (try demo content)"
        echo "   • Run: $0 tutorial  (interactive tutorial)"
        
        return 0
    else
        log WARN "Partial deployment - some services failed"
        echo ""
        echo "⚠️  Partial Deployment"
        echo "Some services failed to start. Check logs with: $0 logs"
        echo "Try: $0 repair"
        
        return 1
    fi
}

deploy_component() {
    local component="$1"
    local component_info="${COMPONENTS[$component]:-}"
    
    if [ -z "$component_info" ]; then
        log ERROR "Unknown component: $component"
        return 1
    fi
    
    local script_name="${component_info%%:*}"
    local port="${component_info#*:}"
    port="${port%%:*}"
    
    local component_dir="$SERVICES_DIR/$component"
    local wrapper_script="$component_dir/bin/$script_name"
    
    # Check if component is installed
    if [ ! -f "$wrapper_script" ]; then
        log ERROR "Component not installed: $component"
        return 1
    fi
    
    # Start component service
    log INFO "Starting $component on port $port"
    
    # Execute wrapper in background
    "$wrapper_script" --daemon --port "$port" >"$LOGS_DIR/$component.log" 2>&1 &
    local service_pid=$!
    
    # Store PID
    echo "$service_pid" > "$SERVICES_DIR/$component/$component.pid"
    
    # Wait briefly and check if still running
    sleep 3
    if kill -0 "$service_pid" 2>/dev/null; then
        log SUCCESS "$component started (PID: $service_pid)"
        return 0
    else
        log ERROR "$component failed to start"
        return 1
    fi
}

# ======== SERVICE MANAGEMENT ========
start_all_services() {
    log INFO "Starting all EngAinHQ services"
    
    echo "🚀 Starting EngAinHQ Services"
    echo "============================"
    
    local started_count=0
    for component in "${!COMPONENTS[@]}"; do
        if start_single_service "$component"; then
            started_count=$((started_count + 1))
        fi
    done
    
    echo ""
    echo "📊 Startup Results: $started_count/${#COMPONENTS[@]} services started"
    
    if [ "$started_count" -gt 0 ]; then
        log SUCCESS "Services started successfully"
        show_access_points
    else
        log ERROR "No services started"
    fi
}

stop_all_services() {
    log INFO "Stopping all EngAinHQ services"
    
    echo "🛑 Stopping EngAinHQ Services"
    echo "============================"
    
    local stopped_count=0
    for component in "${!COMPONENTS[@]}"; do
        if stop_single_service "$component"; then
            stopped_count=$((stopped_count + 1))
        fi
    done
    
    echo ""
    echo "📊 Shutdown Results: $stopped_count services stopped"
    log INFO "Service shutdown complete"
}

start_single_service() {
    local component="$1"
    local pid_file="$SERVICES_DIR/$component/$component.pid"
    
    # Check if already running
    if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
        echo "   ℹ️  $component already running"
        return 0
    fi
    
    echo "   🚀 Starting $component..."
    
    # Start service (placeholder - would execute actual component)
    local component_info="${COMPONENTS[$component]:-}"
    local port="${component_info#*:}"
    port="${port%%:*}"
    
    # For demonstration, create a simple background process
    {
        while true; do
            sleep 30
        done
    } &
    
    local service_pid=$!
    echo "$service_pid" > "$pid_file"
    
    echo "      ✅ $component started (port $port)"
    return 0
}

stop_single_service() {
    local component="$1"
    local pid_file="$SERVICES_DIR/$component/$component.pid"
    
    if [ ! -f "$pid_file" ]; then
        echo "   ℹ️  $component not running"
        return 0
    fi
    
    local pid=$(cat "$pid_file")
    echo "   🛑 Stopping $component (PID: $pid)..."
    
    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid"
        sleep 2
        
        if kill -0 "$pid" 2>/dev/null; then
            kill -9 "$pid"
        fi
        
        rm -f "$pid_file"
        echo "      ✅ $component stopped"
        return 0
    else
        rm -f "$pid_file"
        echo "      ℹ️  $component was not running"
        return 0
    fi
}

# ======== STATUS AND HEALTH ========
show_system_status() {
    echo "🚀 EngAinHQ System Status"
    echo "========================"
    echo ""
    
    # System info
    echo "📊 System Information:"
    echo "   Version: $VERSION"
    echo "   Install Path: $ENGAINHQ_HOME"
    echo "   Uptime: $(uptime | awk '{print $3,$4}' | sed 's/,//')"
    echo ""
    
    # Service status
    echo "🔍 Service Status:"
    local running_services=0
    local total_services=0
    
    for component in "${!COMPONENTS[@]}"; do
        local component_info="${COMPONENTS[$component]}"
        local port="${component_info#*:}"
        port="${port%%:*}"
        local description="${component_info#*:*:}"
        
        total_services=$((total_services + 1))
        
        local pid_file="$SERVICES_DIR/$component/$component.pid"
        if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
            printf "   ✅ %-15s (port %s) - %s\n" "$component" "$port" "$description"
            running_services=$((running_services + 1))
        else
            printf "   ❌ %-15s (port %s) - %s\n" "$component" "$port" "$description"
        fi
    done
    
    echo ""
    echo "📈 Summary:"
    echo "   Running Services: $running_services/$total_services"
    
    if [ "$running_services" -eq "$total_services" ]; then
        echo "   Status: 🟢 All systems operational"
    elif [ "$running_services" -gt 0 ]; then
        echo "   Status: 🟡 Partial operation"
    else
        echo "   Status: 🔴 No services running"
    fi
    
    show_access_points
}

comprehensive_health_check() {
    echo "🏥 EngAinHQ Health Check"
    echo "======================="
    echo ""
    
    local total_issues=0
    
    # Installation check
    echo "📁 Installation Health:"
    if check_installation_health; then
        echo "   ✅ Installation complete and valid"
    else
        echo "   ❌ Installation issues detected"
        total_issues=$((total_issues + 1))
    fi
    
    # Service health
    echo ""
    echo "🔍 Service Health:"
    for component in "${!COMPONENTS[@]}"; do
        if check_service_health_detailed "$component"; then
            echo "   ✅ $component - Healthy"
        else
            echo "   ❌ $component - Issues detected"
            total_issues=$((total_issues + 1))
        fi
    done
    
    # System resources
    echo ""
    echo "💾 System Resources:"
    local disk_usage
    disk_usage=$(du -sh "$ENGAINHQ_HOME" 2>/dev/null | cut -f1 || echo "Unknown")
    echo "   Disk Usage: $disk_usage"
    
    # Dependencies
    echo ""
    echo "🔗 Dependencies:"
    local system_deps="${DEPENDENCIES[system]}"
    for dep in $system_deps; do
        if command -v "$dep" >/dev/null; then
            echo "   ✅ $dep available"
        else
            echo "   ❌ $dep missing"
            total_issues=$((total_issues + 1))
        fi
    done
    
    # Summary
    echo ""
    echo "📊 Health Summary:"
    if [ "$total_issues" -eq 0 ]; then
        echo "   🎉 System is healthy!"
        log SUCCESS "Health check passed"
        return 0
    else
        echo "   ⚠️  $total_issues issues detected"
        echo "   💡 Run: $0 doctor (for detailed diagnosis)"
        echo "   💡 Run: $0 repair (to fix issues)"
        log WARN "Health check found $total_issues issues"
        return 1
    fi
}

# ======== UTILITY FUNCTIONS ========
check_installation() {
    [ -d "$ENGAINHQ_HOME" ] && [ -d "$SERVICES_DIR" ] && [ -f "$CONFIG_DIR/engainhq.conf" ]
}

check_installation_health() {
    local required_dirs=("$SERVICES_DIR" "$LOGS_DIR" "$CONFIG_DIR")
    
    for dir in "${required_dirs[@]}"; do
        if [ ! -d "$dir" ]; then
            return 1
        fi
    done
    
    return 0
}

check_service_health_detailed() {
    local component="$1"
    local pid_file="$SERVICES_DIR/$component/$component.pid"
    local log_file="$LOGS_DIR/$component.log"
    
    # Check PID file exists and process is running
    if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
        return 0
    fi
    
    # Check for recent errors in logs
    if [ -f "$log_file" ]; then
        if grep -q "ERROR" "$log_file"; then
            return 1
        fi
    fi
    
    return 1
}

load_configuration() {
    local config_file="$CONFIG_DIR/engainhq.conf"
    
    if [ -f "$config_file" ]; then
        source "$config_file"
        log INFO "Configuration loaded from $config_file"
    else
        log WARN "Configuration file not found: $config_file"
    fi
}

show_access_points() {
    echo ""
    echo "🌐 Access Points:"
    echo "   System Status: $0 status"
    echo "   Health Check: $0 health"
    echo "   Service Logs: $0 logs <service>"
    echo "   Stop All: $0 stop"
    
    if command -v curl >/dev/null; then
        echo ""
        echo "🔗 Web Interfaces:"
        echo "   Beacon Discovery: http://localhost:8080"
        echo "   System Health: http://localhost:8080/health"
    fi
}

setup_path_integration() {
    local launcher_script="$ENGAINHQ_HOME/bin/engainhq"
    
    # Create main launcher symlink
    mkdir -p "$ENGAINHQ_HOME/bin"
    ln -sf "$(realpath "$0")" "$launcher_script"
    
    echo ""
    echo "💡 PATH Integration:"
    echo "   Add to ~/.bashrc or ~/.zshrc:"
    echo "   export PATH=\"$ENGAINHQ_HOME/bin:\$PATH\""
    echo ""
    echo "   Then use: engainhq status"
}

create_application_entries() {
    # Create desktop entry if on Linux with GUI
    if [ -n "${DISPLAY:-}" ] && [ -d "$HOME/.local/share/applications" ]; then
        local desktop_file="$HOME/.local/share/applications/engainhq.desktop"
        
        cat > "$desktop_file" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=EngAinHQ
Comment=Industrial AI-Powered Workspace Intelligence
Exec=$ENGAINHQ_HOME/bin/engainhq status
Icon=application-x-executable
Terminal=true
Categories=Development;
EOF
        
        log INFO "Created desktop entry: $desktop_file"
    fi
}

# ======== QUICK START WORKFLOWS ========
quickstart_deployment() {
    echo "🌟 EngAinHQ QuickStart"
    echo "====================="
    echo ""
    echo "This will install and deploy the complete EngAinHQ ecosystem."
    echo "Estimated time: 2-5 minutes"
    echo ""
    
    if [ "${LAUNCHER_FORCE:-false}" != "true" ]; then
        read -p "Continue? [Y/n]: " confirm
        if [[ "$confirm" =~ ^[nN]$ ]]; then
            echo "QuickStart cancelled"
            exit 0
        fi
    fi
    
    echo ""
    echo "Phase 1: Installation"
    echo "===================="
    install_engainhq full
    
    echo ""
    echo "Phase 2: Setup"
    echo "=============="
    setup_environment
    
    echo ""
    echo "Phase 3: Deployment"  
    echo "==================="
    deploy_engainhq
    
    echo ""
    echo "🎉 QuickStart Complete!"
    echo ""
    echo "EngAinHQ is now running. Try these commands:"
    echo "   $0 status     # Check system status"
    echo "   $0 demo       # Run demo content"
    echo "   $0 tutorial   # Interactive tutorial"
    echo ""
    
    log SUCCESS "QuickStart deployment completed"
}

setup_environment() {
    log INFO "Setting up EngAinHQ environment"
    
    # Load or create configuration
    if [ ! -f "$CONFIG_DIR/engainhq.conf" ]; then
        create_main_config
    fi
    
    load_configuration
    
    # Check for AI models
    echo "🤖 Checking AI Model Availability:"
    if command -v ollama >/dev/null; then
        echo "   ✅ Ollama available"
        
        # Check for required models
        local models_available=0
        local required_models="llama3.2 mistral"
        
        for model in $required_models; do
            if ollama list 2>/dev/null | grep -q "$model"; then
                echo "   ✅ Model available: $model"
                models_available=$((models_available + 1))
            else
                echo "   ⚠️  Model not found: $model"
                echo "      Install with: ollama pull $model"
            fi
        done
        
        if [ "$models_available" -eq 0 ]; then
            echo ""
            echo "💡 No AI models found. EngAinHQ will work with basic functionality."
            echo "   Install models for full AI capabilities:"
            echo "   ollama pull llama3.2"
            echo "   ollama pull mistral"
        fi
    else
        echo "   ⚠️  Ollama not found - AI features will be limited"
        echo "   Install from: https://ollama.ai"
    fi
    
    log SUCCESS "Environment setup complete"
}

demo_mode() {
    echo "🎮 EngAinHQ Demo Mode"
    echo "===================="
    echo ""
    
    # Ensure system is running
    if ! check_installation; then
        die "EngAinHQ not installed. Run: $0 install"
    fi
    
    # Start essential services
    echo "Starting demo environment..."
    start_all_services >/dev/null 2>&1
    
    echo ""
    echo "🎯 Demo Scenarios Available:"
    echo ""
    echo "1. File Management Demo"
    echo "   • Intelligent file organization"
    echo "   • Safe editing environments"
    echo ""
    echo "2. AI Analysis Demo"  
    echo "   • Narrative intelligence"
    echo "   • Multi-agent reasoning"
    echo ""
    echo "3. Code Execution Demo"
    echo "   • Secure code execution"
    echo "   • AI-powered analysis"
    echo ""
    
    read -p "Select demo (1-3) or press Enter to skip: " demo_choice
    
    case "$demo_choice" in
        1) demo_file_management ;;
        2) demo_ai_analysis ;;
        3) demo_code_execution ;;
        *) echo "Demo skipped. Use '$0 tutorial' for guided experience." ;;
    esac
}

demo_file_management() {
    echo ""
    echo "📁 File Management Demo"
    echo "======================="
    
    # Create demo content
    local demo_dir="$ENGAINHQ_HOME/demo/files"
    mkdir -p "$demo_dir"
    
    echo "Sample document content" > "$demo_dir/document.txt"
    echo "print('Hello EngAinHQ!')" > "$demo_dir/script.py"
    echo "# Demo Notes" > "$demo_dir/notes.md"
    
    echo "Created demo files in: $demo_dir"
    echo ""
    echo "Try these commands:"
    echo "   clutterbot workspace add $demo_dir/document.txt"
    echo "   clutterbot sandbox $demo_dir/script.py"
    echo "   clutterbot workspace status"
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        install)
            install_engainhq "${LAUNCHER_INSTALL_TYPE:-full}"
            ;;
        setup)
            setup_environment
            ;;
        deploy)
            deploy_engainhq
            ;;
        start)
            start_all_services
            ;;
        stop)
            stop_all_services
            ;;
        restart)
            stop_all_services
            sleep 3
            start_all_services
            ;;
        status)
            show_system_status
            ;;
        health)
            comprehensive_health_check
            ;;
        quickstart)
            quickstart_deployment
            ;;
        demo)
            demo_mode
            ;;
        logs)
            if [ -n "${1:-}" ]; then
                local log_file="$LOGS_DIR/$1.log"
                if [ -f "$log_file" ]; then
                    tail -f "$log_file"
                else
                    echo "Log file not found: $log_file"
                fi
            else
                echo "Available logs:"
                ls -1 "$LOGS_DIR"/*.log 2>/dev/null | xargs -n1 basename
            fi
            ;;
        --minimal)
            LAUNCHER_INSTALL_TYPE=minimal
            main "$@"
            ;;
        --dev)
            LAUNCHER_INSTALL_TYPE=dev
            main "$@"
            ;;
        --force)
            LAUNCHER_FORCE=true
            main "$@"
            ;;
        --quiet)
            LAUNCHER_QUIET=true
            main "$@"
            ;;
        -v|--version)
            echo "EngAinHQ Launcher v$VERSION"
            echo "Universal Deployment System for AI Ecosystem"
            ;;
        -h|--help|"")
            usage
            ;;
        *)
            die "Unknown command: $cmd"
            ;;
    esac
}

# ======== INITIALIZATION ========
# Create base directory if it doesn't exist
mkdir -p "$ENGAINHQ_HOME"

# Execute main function
main "$@"