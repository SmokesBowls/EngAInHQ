#!/bin/bash
# AI EMPIRE GUARDIAN - FIXED VERSION
set -euo pipefail

EMPIRE_HOME="$HOME/.engainhq"
LOG_DIR="$EMPIRE_HOME/logs"
PID_DIR="$EMPIRE_HOME/run"
LOG_FILE="$LOG_DIR/guardian.log"

# Service definitions (name:port:script)
SERVICE_MAP=(
    "beacon:8081:services/beacon_discovery/minimal_beacon.py"
    "zw_broker:5010:zw_broker.py"
    "traeagent:4002:trae/traeagent.sh"
    "speaker:8085:speaker/speaker_agent.sh"
    "mrlore:7006:mrlore/mrlore.sh"
    "council:8001:council/council.sh"
    "orchestrator:9001:orchestrator/orchestrator.sh"
)

# Initialize directories
initialize() {
    mkdir -p "$LOG_DIR" "$PID_DIR"
    touch "$LOG_FILE"
}

log() {
    local message="$*"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $message" | tee -a "$LOG_FILE"
}

# Port management
get_available_port() {
    local original_port=$1
    local current_port=$original_port
    
    for _ in {1..100}; do
        if ! lsof -i :$current_port >/dev/null 2>&1; then
            echo $current_port
            return 0
        fi
        ((current_port++))
    done
    
    log "🚨 ERROR: No available ports near $original_port"
    return 1
}

# Service control
start_service() {
    local service_name="$1"
    local base_port="$2"
    local script_path="$3"
    local actual_port
    
    if ! actual_port=$(get_available_port "$base_port"); then
        return 1
    fi
    
    local pid_file="$PID_DIR/$service_name.pid"
    local log_file="$LOG_DIR/${service_name}.log"
    
    log "🚀 Launching $service_name on port $actual_port"
    
    cd "$EMPIRE_HOME"
    nohup bash -c "exec -a $service_name ./$script_path --beacon $actual_port" >> "$log_file" 2>&1 &
    local pid=$!
    
    echo $pid > "$pid_file"
    log "📝 PID $pid | Port $actual_port | $service_name"
    
    # Health check with timeout
    local attempts=0
    while ((attempts++ < 10)); do
        sleep 1
        if curl -sSf "http://localhost:$actual_port/health" >/dev/null 2>&1; then
            log "✅ $service_name operational"
            return 0
        fi
    done
    
    log "⚠️ WARNING: $service_name health check failed (port $actual_port)"
    return 1
}

stop_service() {
    local service_name="$1"
    local pid_file="$PID_DIR/$service_name.pid"
    
    [[ ! -f "$pid_file" ]] && return 0
    
    local pid=$(<"$pid_file")
    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid" && log "🛑 Stopped $service_name (PID $pid)"
    fi
    rm -f "$pid_file"
    return 0
}

# Cleanup processes
cleanup_environment() {
    log "🧹 SYSTEM CLEANUP INITIATED"
    
    # Stop registered services
    for entry in "${SERVICE_MAP[@]}"; do
        IFS=':' read -r name _ _ <<< "$entry"
        stop_service "$name"
    done
    
    # Clean residual processes
    pkill -f "beacon_discovery|zw_broker|mrlore|council|orchestrator|traeagent|speaker" 2>/dev/null || true
    sleep 2
    
    log "✅ ENVIRONMENT RESET COMPLETE"
}

# Start the empire
start_empire() {
    log "🌟 AI EMPIRE START SEQUENCE INITIATED"
    
    cleanup_environment
    
    local success_count=0
    for entry in "${SERVICE_MAP[@]}"; do
        IFS=':' read -r name port script <<< "$entry"
        if start_service "$name" "$port" "$script"; then
            ((success_count++))
        fi
        sleep 1
    done
    
    local total_services="${#SERVICE_MAP[@]}"
    log "📊 BOOT STATUS: $success_count/$total_services services operational"
    
    if ((success_count == total_services)); then
        log "🚀 EMPIRE FULLY OPERATIONAL"
    elif ((success_count >= total_services/2)); then
        log "⚡ PARTIAL OPERATION: $success_count/$total_services services"
    else
        log "⚠️ CRITICAL: Only $success_count/$total_services services started"
    fi
}

# Status check
check_status() {
    log "🔍 SYSTEM STATUS REPORT"
    
    local active_count=0
    for entry in "${SERVICE_MAP[@]}"; do
        IFS=':' read -r name port _ <<< "$entry"
        local status="🔴 DOWN"
        local pid_file="$PID_DIR/$name.pid"
        
        if [[ -f "$pid_file" ]] && kill -0 "$(<"$pid_file")" 2>/dev/null; then
            if curl -sSf "http://localhost:$port/health" >/dev/null 2>&1; then
                status="🟢 OPERATIONAL"
                ((active_count++))
            else
                status="🟡 RUNNING (UNHEALTHY)"
            fi
        fi
        
        printf "%-12s %-20s Port: %-4s\n" "$name" "$status" "$port" | tee -a "$LOG_FILE"
    done
    
    log "📈 SYSTEM HEALTH: $active_count/${#SERVICE_MAP[@]} services"
}

# Main controller
main() {
    initialize
    case "${1:-}" in
        start)
            start_empire
            ;;
        stop)
            cleanup_environment
            ;;
        status)
            check_status
            ;;
        restart)
            cleanup_environment
            sleep 2
            start_empire
            ;;
        *)
            echo "Usage: $0 {start|stop|restart|status}"
            exit 1
            ;;
    esac
}

main "$@"
