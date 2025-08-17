#!/usr/bin/env bash
# ClutterBot System Dispatcher - clutterbot.sh
# Universal entry point for the ClutterBot ecosystem
set -euo pipefail

readonly VERSION="2.0.0"
readonly SERVICE_NAME="clutterbot-dispatcher"

# ======== DISCOVERY AND PATHS ========
# Try to find ClutterBot installation
if [ -n "${CB_HOME:-}" ]; then
    CLUTTERBOT_ROOT="$CB_HOME"
elif [ -f "$(dirname "$0")/lib/cb_common.sh" ]; then
    CLUTTERBOT_ROOT="$(dirname "$0")"
elif [ -f "$HOME/.clutterbot/lib/cb_common.sh" ]; then
    CLUTTERBOT_ROOT="$HOME/.clutterbot"
else
    echo "❌ ClutterBot installation not found!" >&2
    echo "   Set CB_HOME environment variable or ensure proper installation." >&2
    exit 1
fi

# Source common library
source "$CLUTTERBOT_ROOT/lib/cb_common.sh"

# ======== SERVICE REGISTRY ========
declare -A SERVICES=(
    [sandbox]="bin/clutterbot_sandbox.sh"
    [workspace]="bin/clutterbot_workspace.sh" 
    [butler]="bin/clutterbot_butler.sh"
)

declare -A SERVICE_DESCRIPTIONS=(
    [sandbox]="🧪 Safe file editing in isolated environments"
    [workspace]="🏢 Virtual workspace organization without risk"
    [butler]="🤵 AI-powered assistance and project orchestration"
)

declare -A SERVICE_PORTS=(
    [sandbox]=8081
    [workspace]=8082
    [butler]=8083
)

usage() {
cat <<EOF
🤖 ClutterBot System v$VERSION
Industrial AI-Powered Workspace Intelligence

Usage: $0 [SERVICE] [ARGS...] | [SYSTEM_COMMAND]

Services:
  sandbox      - Safe file editing system
  workspace    - Virtual organization system  
  butler       - AI assistance and orchestration

System Commands:
  status       - Show all service status
  start        - Start all services as microservices
  stop         - Stop all running services
  health       - Comprehensive health check
  install      - Install/setup ClutterBot system
  update       - Update system components
  logs         - Show recent system logs

Global Options:
  --version    - Show version information
  --help       - Show this help
  --beacon     - Start system in beacon mode (all services)
  --config     - Show configuration information

Examples:
  $0 sandbox script.sh           # Edit file safely
  $0 workspace enter             # Open virtual workspace
  $0 butler welcome              # AI welcome routine
  $0 start                       # Start all services
  $0 status                      # Check system status

Service Details:
EOF

    for service in "${!SERVICES[@]}"; do
        echo "  $service - ${SERVICE_DESCRIPTIONS[$service]}"
    done
    
    echo ""
    echo "For service-specific help: $0 [SERVICE] --help"
}

# ======== SERVICE MANAGEMENT ========
check_service_exists() {
    local service="$1"
    local service_script="$CLUTTERBOT_ROOT/${SERVICES[$service]:-}"
    
    if [ -z "${SERVICES[$service]:-}" ]; then
        return 1
    fi
    
    if [ ! -f "$service_script" ]; then
        log ERROR "Service script not found: $service_script"
        return 1
    fi
    
    if [ ! -x "$service_script" ]; then
        log ERROR "Service script not executable: $service_script"
        return 1
    fi
    
    return 0
}

execute_service() {
    local service="$1"
    shift
    
    if ! check_service_exists "$service"; then
        die "Service not found: $service"
    fi
    
    local service_script="$CLUTTERBOT_ROOT/${SERVICES[$service]}"
    log INFO "Executing: $service $*"
    exec "$service_script" "$@"
}

# ======== SYSTEM COMMANDS ========
show_system_status() {
    echo "🤖 ClutterBot System Status"
    echo "=========================="
    echo ""
    echo "Installation: $CLUTTERBOT_ROOT"
    echo "Version: $VERSION"
    echo "Configuration: $CB_CONFIG"
    echo ""
    
    echo "📊 Service Status:"
    for service in "${!SERVICES[@]}"; do
        local script_path="$CLUTTERBOT_ROOT/${SERVICES[$service]}"
        local port="${SERVICE_PORTS[$service]}"
        
        # Check if service script exists and is executable
        if [ -f "$script_path" ] && [ -x "$script_path" ]; then
            local status="✅ Available"
            
            # Check if running as beacon
            local pid_file="$CB_RUN_DIR/$service.pid"
            if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
                status="🚀 Running (beacon on port $port)"
                
                # Test beacon connectivity
                if command -v curl >/dev/null; then
                    if curl -s --connect-timeout 2 "http://localhost:$port/health" >/dev/null; then
                        status="🚀 Running (healthy on port $port)"
                    else
                        status="⚠️  Running (port $port not responding)"
                    fi
                fi
            fi
        else
            local status="❌ Not found"
        fi
        
        printf "   %-12s %s\n" "$service" "$status"
    done
    
    # Show system resources
    echo ""
    echo "💾 System Resources:"
    local disk_usage
    disk_usage=$(du -sh "$CLUTTERBOT_ROOT" 2>/dev/null | cut -f1 || echo "Unknown")
    echo "   Installation Size: $disk_usage"
    
    local data_usage
    data_usage=$(du -sh "$CB_DATA_DIR" 2>/dev/null | cut -f1 || echo "Unknown")
    echo "   Data Usage: $data_usage"
    
    # Show recent activity
    echo ""
    echo "📈 Recent Activity:"
    if [ -f "$CB_LOG_DIR/clutterbot.log" ]; then
        tail -3 "$CB_LOG_DIR/clutterbot.log" | while read -r line; do
            echo "   $line"
        done
    else
        echo "   No recent activity"
    fi
}

start_all_services() {
    log INFO "Starting all ClutterBot services in beacon mode"
    echo "🚀 Starting ClutterBot System..."
    echo ""
    
    local started_services=()
    local failed_services=()
    
    for service in "${!SERVICES[@]}"; do
        local port="${SERVICE_PORTS[$service]}"
        local script_path="$CLUTTERBOT_ROOT/${SERVICES[$service]}"
        
        echo "Starting $service on port $port..."
        
        if "$script_path" --beacon "$port" >/dev/null 2>&1; then
            started_services+=("$service:$port")
            log INFO "Started $service service on port $port"
        else
            failed_services+=("$service")
            log ERROR "Failed to start $service service"
        fi
        
        sleep 1  # Brief delay between service starts
    done
    
    echo ""
    echo "✅ Services Started:"
    printf '   🚀 %s\n' "${started_services[@]}"
    
    if [ ${#failed_services[@]} -gt 0 ]; then
        echo ""
        echo "❌ Failed to Start:"
        printf '   💥 %s\n' "${failed_services[@]}"
    fi
    
    echo ""
    echo "🌐 System Dashboard: http://localhost:8081"
    echo "💡 Use '$0 stop' to shutdown all services"
}

stop_all_services() {
    log INFO "Stopping all ClutterBot services"
    echo "🛑 Stopping ClutterBot System..."
    echo ""
    
    local stopped_count=0
    
    for service in "${!SERVICES[@]}"; do
        local pid_file="$CB_RUN_DIR/$service.pid"
        
        if [ -f "$pid_file" ]; then
            local pid
            pid=$(cat "$pid_file")
            
            if kill -0 "$pid" 2>/dev/null; then
                echo "Stopping $service (PID $pid)..."
                kill "$pid"
                sleep 1
                
                # Force kill if still running
                if kill -0 "$pid" 2>/dev/null; then
                    kill -9 "$pid"
                    log WARN "Force killed $service service"
                fi
                
                stopped_count=$((stopped_count + 1))
                log INFO "Stopped $service service"
            fi
            
            rm -f "$pid_file"
        fi
    done
    
    echo ""
    if [ "$stopped_count" -gt 0 ]; then
        echo "✅ Stopped $stopped_count services"
    else
        echo "ℹ️  No running services found"
    fi
}

run_health_check() {
    echo "🏥 ClutterBot System Health Check"
    echo "================================"
    echo ""
    
    local issues=()
    local warnings=()
    local info=()
    
    # Check installation
    if [ ! -d "$CLUTTERBOT_ROOT" ]; then
        issues+=("Installation directory missing: $CLUTTERBOT_ROOT")
    fi
    
    if [ ! -f "$CLUTTERBOT_ROOT/lib/cb_common.sh" ]; then
        issues+=("Common library missing: $CLUTTERBOT_ROOT/lib/cb_common.sh")
    fi
    
    # Check services
    for service in "${!SERVICES[@]}"; do
        local script_path="$CLUTTERBOT_ROOT/${SERVICES[$service]}"
        
        if [ ! -f "$script_path" ]; then
            issues+=("Service missing: $service ($script_path)")
        elif [ ! -x "$script_path" ]; then
            warnings+=("Service not executable: $service")
        else
            info+=("Service OK: $service")
        fi
    done
    
    # Check directories
    local required_dirs=("$CB_DATA_DIR" "$CB_LOG_DIR" "$CB_RUN_DIR")
    for dir in "${required_dirs[@]}"; do
        if [ ! -d "$dir" ]; then
            warnings+=("Directory missing: $dir (will be created)")
        elif [ ! -w "$dir" ]; then
            issues+=("Directory not writable: $dir")
        fi
    done
    
    # Check disk space
    local available_kb
    available_kb=$(df "$CLUTTERBOT_ROOT" | tail -1 | awk '{print $4}')
    local available_mb=$((available_kb / 1024))
    
    if [ "$available_mb" -lt 100 ]; then
        warnings+=("Low disk space: ${available_mb}MB available")
    fi
    
    # Check dependencies
    local dependencies=("bash" "python3" "curl")
    for dep in "${dependencies[@]}"; do
        if ! command -v "$dep" >/dev/null; then
            issues+=("Missing dependency: $dep")
        fi
    done
    
    # Display results
    echo "📊 Health Check Results:"
    echo ""
    
    if [ ${#info[@]} -gt 0 ]; then
        echo "✅ OK:"
        printf '   %s\n' "${info[@]}"
        echo ""
    fi
    
    if [ ${#warnings[@]} -gt 0 ]; then
        echo "⚠️  Warnings:"
        printf '   %s\n' "${warnings[@]}"
        echo ""
    fi
    
    if [ ${#issues[@]} -gt 0 ]; then
        echo "❌ Issues:"
        printf '   %s\n' "${issues[@]}"
        echo ""
        echo "🔧 Run '$0 install' to fix installation issues"
        return 1
    else
        echo "🎉 All systems healthy!"
        return 0
    fi
}

install_system() {
    echo "🔧 ClutterBot System Installation"
    echo "================================"
    echo ""
    
    log INFO "Installing/updating ClutterBot system"
    
    # Create directory structure
    local dirs=("$CB_HOME" "$CB_DATA_DIR" "$CB_LOG_DIR" "$CB_RUN_DIR")
    for dir in "${dirs[@]}"; do
        if [ ! -d "$dir" ]; then
            run mkdir -p "$dir"
            echo "✅ Created directory: $dir"
        fi
    done
    
    # Make scripts executable
    for service in "${!SERVICES[@]}"; do
        local script_path="$CLUTTERBOT_ROOT/${SERVICES[$service]}"
        if [ -f "$script_path" ]; then
            run chmod +x "$script_path"
            echo "✅ Made executable: $(basename "$script_path")"
        fi
    done
    
    # Create config if missing
    if [ ! -f "$CB_CONFIG" ]; then
        init_clutterbot_env
        echo "✅ Created configuration: $CB_CONFIG"
    fi
    
    # Add to PATH if requested
    echo ""
    echo "💡 Optional: Add ClutterBot to your PATH"
    echo "   Add to ~/.bashrc or ~/.zshrc:"
    echo "   export PATH=\"$CLUTTERBOT_ROOT:\$PATH\""
    echo ""
    echo "🎉 Installation complete!"
    
    log INFO "Installation completed successfully"
}

show_logs() {
    echo "📜 ClutterBot System Logs"
    echo "========================"
    echo ""
    
    if [ ! -d "$CB_LOG_DIR" ]; then
        echo "No log directory found: $CB_LOG_DIR"
        return
    fi
    
    # Show recent logs from all services
    for service in "${!SERVICES[@]}"; do
        local log_file="$CB_LOG_DIR/$service.log"
        if [ -f "$log_file" ] && [ -s "$log_file" ]; then
            echo "📄 $service service:"
            tail -5 "$log_file" | while read -r line; do
                echo "   $line"
            done
            echo ""
        fi
    done
    
    # Show system logs
    local system_log="$CB_LOG_DIR/clutterbot.log"
    if [ -f "$system_log" ] && [ -s "$system_log" ]; then
        echo "📄 System logs:"
        tail -10 "$system_log" | while read -r line; do
            echo "   $line"
        done
    fi
}

show_config() {
    echo "⚙️ ClutterBot Configuration"
    echo "=========================="
    echo ""
    echo "Installation Root: $CLUTTERBOT_ROOT"
    echo "Data Directory: $CB_DATA_DIR"
    echo "Configuration File: $CB_CONFIG"
    echo "Log Directory: $CB_LOG_DIR"
    echo "Runtime Directory: $CB_RUN_DIR"
    echo ""
    
    if [ -f "$CB_CONFIG" ]; then
        echo "📄 Current Configuration:"
        while read -r line; do
            if [[ "$line" =~ ^[^#].* ]]; then
                echo "   $line"
            fi
        done < "$CB_CONFIG"
    else
        echo "⚠️  Configuration file not found"
    fi
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        # System commands
        -v|--version)
            echo "ClutterBot System v$VERSION"
            echo "Industrial AI-Powered Workspace Intelligence"
            exit 0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --config)
            show_config
            exit 0
            ;;
        status)
            show_system_status
            exit 0
            ;;
        start)
            start_all_services
            exit 0
            ;;
        stop)
            stop_all_services
            exit 0
            ;;
        --beacon)
            start_all_services
            exit 0
            ;;
        health)
            run_health_check
            exit $?
            ;;
        install)
            install_system
            exit 0
            ;;
        logs)
            show_logs
            exit 0
            ;;
        
        # Service delegation
        sandbox|workspace|butler)
            execute_service "$cmd" "$@"
            # This won't return due to exec
            ;;
        
        # Help and defaults
        "")
            usage
            exit 0
            ;;
        *)
            if [[ "$cmd" =~ ^- ]]; then
                echo "Unknown option: $cmd" >&2
                usage >&2
                exit 1
            else
                echo "Unknown service: $cmd" >&2
                echo "" >&2
                echo "Available services: ${!SERVICES[*]}" >&2
                exit 1
            fi
            ;;
    esac
}

# ======== INITIALIZATION ========
# Initialize environment on load
init_clutterbot_env >/dev/null 2>&1 || true

# Execute main function
main "$@"