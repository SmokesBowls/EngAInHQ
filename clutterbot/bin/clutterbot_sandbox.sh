#!/usr/bin/env bash
SERVICE_NAME=sandbox
# ClutterBot Sandbox Editor - bin/clutterbot_sandbox.sh
# Industrial-grade safe file editing system
set -euo pipefail
source "$(dirname "$0")/../lib/cb_common.sh"

readonly VERSION="2.0.0"
readonly SERVICE_NAME="sandbox"

# ======== CONFIGURATION ========
readonly SANDBOX_DIR="$CB_DATA_DIR/sandbox"
readonly BACKUP_DIR="$CB_DATA_DIR/backups"
readonly WARROOM_DIR="${WARROOM_DIR:-$HOME/warroom}"

usage() {
cat <<EOF
🧪 ClutterBot Sandbox Editor v$VERSION
Edit safely. Deploy tactically.

Usage: $0 [OPTIONS] [FILE]

Commands:
  $0 <file>                    - Edit file in sandbox mode
  $0 --validate <file>         - Validate script syntax only  
  $0 --history                 - Show edit history
  $0 --cleanup                 - Clean old sandbox files
  $0 --deploy <sandbox-file>   - Deploy from sandbox to original location

Options:
  --beacon [PORT]             - Run as micro-service (default: 8081)
  --editor <EDITOR>           - Override default editor
  --no-backup                 - Skip automatic backup
  --dry-run                   - Preview actions without execution
  --version                   - Show version information
  --help                      - Show this help

Features:
  🔒 Safe editing in isolated sandbox
  📦 Automatic backups before deployment  
  🧠 Script validation pre-deployment
  📜 Git integration (optional)
  🛡️ Permission detection and fallbacks

Examples:
  $0 myscript.sh              # Edit script safely
  $0 --validate deploy.py     # Check syntax only
  $0 --deploy sandbox/fix.sh  # Deploy tested changes
EOF
}

# ======== SANDBOX MANAGEMENT ========
init_sandbox() {
    run mkdir -p "$SANDBOX_DIR" "$BACKUP_DIR" "$WARROOM_DIR"
    
    # Create warroom structure if it doesn't exist
    run mkdir -p "$WARROOM_DIR"/{active,archive,staging}
    
    log INFO "Sandbox environment initialized"
}

create_sandbox_copy() {
    local original_file="$1"
    local sandbox_name="${2:-$(basename "$original_file")}"
    local sandbox_path="$SANDBOX_DIR/$sandbox_name"
    
    # Create backup of original
    if [ "${CB_AUTO_BACKUP:-true}" = "true" ] && [ -f "$original_file" ]; then
        smart_backup "$original_file"
    fi
    
    # Copy to sandbox
    if [ -f "$original_file" ]; then
        run cp "$original_file" "$sandbox_path"
        log INFO "Created sandbox copy: $sandbox_path"
    else
        # New file - create empty sandbox file
        run touch "$sandbox_path"
        log INFO "Created new file in sandbox: $sandbox_path"
    fi
    
    # Store original path metadata
    echo "$original_file" > "$sandbox_path.origin"
    
    echo "$sandbox_path"
}

# ======== PERMISSION DETECTION ========
check_file_permissions() {
    local target="$1"
    local target_dir
    target_dir="$(dirname "$target")"
    
    local issues=()
    
    # Check directory writability
    if [ ! -w "$target_dir" ]; then
        issues+=("Directory not writable: $target_dir")
    fi
    
    # Check file writability (if exists)
    if [ -f "$target" ] && [ ! -w "$target" ]; then
        issues+=("File is read-only: $target")
    fi
    
    # Check mount point
    if mount | grep -q "$target_dir.*ro,"; then
        issues+=("Filesystem mounted read-only")
    fi
    
    if [ ${#issues[@]} -gt 0 ]; then
        log WARN "Permission issues detected:"
        printf '  - %s\n' "${issues[@]}" >&2
        log INFO "Solution: Editing in sandbox, deploy manually when ready"
        return 1
    fi
    
    return 0
}

# ======== EDITOR INTEGRATION ========
launch_editor() {
    local file="$1"
    local editor="${CB_EDITOR_OVERRIDE:-$(detect_editor)}"
    
    log INFO "[${CB_TS}] sandbox: Opening ${SANDBOX_FILE} with ${CB_DEFAULT_EDITOR:-nano}
    
    case "$editor" in
        micro)
            "$editor" "$file"
            ;;
        nano)
            "$editor" "$file"
            ;;
        vim|vi)
            "$editor" "$file"
            ;;
        code|subl)
            "$editor" "$file" && log INFO "Launched external editor"
            ;;
        cat)
            log WARN "No suitable editor found, displaying file content:"
            cat "$file"
            ;;
        *)
            if command -v "$editor" >/dev/null; then
                "$editor" "$file"
            else
                die "Editor not found: $editor"
            fi
            ;;
    esac
}

# ======== DEPLOYMENT SYSTEM ========
deploy_from_sandbox() {
    local sandbox_file="$1"
    
    # Check if it's actually in sandbox
    if [[ "$sandbox_file" != "$SANDBOX_DIR"* ]]; then
        die "File is not in sandbox: $sandbox_file"
    fi
    
    # Get original path
    local origin_file="$sandbox_file.origin"
    if [ ! -f "$origin_file" ]; then
        die "Cannot find original path for: $sandbox_file"
    fi
    
    local original_path
    original_path="$(cat "$origin_file")"
    
    log INFO "Deploying: $sandbox_file -> $original_path"
    
    # Validate before deployment
    if ! validate_file "$sandbox_file"; then
        log ERROR "Validation failed, deployment cancelled"
        return 1
    fi
    
    # Create backup of current version
    if [ -f "$original_path" ]; then
        smart_backup "$original_path"
    fi
    
    # Deploy
    run cp "$sandbox_file" "$original_path"
    log INFO "✅ Deployment successful: $original_path"
    
    # Optional: Make executable if it's a script
    if [[ "$original_path" =~ \.(sh|py|pl|rb)$ ]]; then
        run chmod +x "$original_path"
        log INFO "Made executable: $original_path"
    fi
}

# ======== HISTORY AND CLEANUP ========
show_edit_history() {
    log INFO "Recent sandbox activity:"
    
    if [ -d "$SANDBOX_DIR" ]; then
        find "$SANDBOX_DIR" -type f ! -name "*.origin" -printf '%TY-%Tm-%Td %TH:%TM  %f\n' | sort -r | head -20
    fi
    
    echo ""
    log INFO "Recent deployments:"
    
    if [ -d "$BACKUP_DIR" ]; then
        find "$BACKUP_DIR" -type f -printf '%TY-%Tm-%Td %TH:%TM  %f\n' | sort -r | head -10
    fi
}

cleanup_sandbox() {
    log INFO "Cleaning up old sandbox files..."
    
    # Remove sandbox files older than 7 days
    local old_files
    old_files=$(find "$SANDBOX_DIR" -type f -mtime +7 2>/dev/null | wc -l)
    
    if [ "$old_files" -gt 0 ]; then
        run find "$SANDBOX_DIR" -type f -mtime +7 -delete
        log INFO "Removed $old_files old sandbox files"
    else
        log INFO "No old files to clean"
    fi
    
    # Remove orphaned .origin files
    find "$SANDBOX_DIR" -name "*.origin" | while read -r origin_file; do
        local base_file="${origin_file%.origin}"
        if [ ! -f "$base_file" ]; then
            run rm "$origin_file"
            log INFO "Removed orphaned origin file: $(basename "$origin_file")"
        fi
    done
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        --beacon)
            start_beacon "$SERVICE_NAME" "${1:-8081}"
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
        --validate)
            [ $# -eq 0 ] && die "Missing file argument for --validate"
            validate_file "$1"
            exit $?
            ;;
        --history)
            show_edit_history
            exit 0
            ;;
        --cleanup)
            cleanup_sandbox
            exit 0
            ;;
        --deploy)
            [ $# -eq 0 ] && die "Missing file argument for --deploy"
            deploy_from_sandbox "$1"
            exit $?
            ;;
        --editor)
            [ $# -eq 0 ] && die "Missing editor argument"
            CB_EDITOR_OVERRIDE="$1"
            shift
            # Continue to file editing
            ;;
        --no-backup)
            CB_AUTO_BACKUP=false
            # Continue to file editing
            ;;
        --dry-run)
            CB_DRY_RUN=true
            # Continue to file editing  
            ;;
        "")
            usage
            exit 0
            ;;
        *)
            # File to edit
            edit_file_safely "$cmd"
            exit $?
            ;;
    esac
}

# ======== SAFE EDITING WORKFLOW ========
edit_file_safely() {
    local target_file="$1"
    
    # Handle relative paths
    if [[ "$target_file" != /* ]]; then
        target_file="$(pwd)/$target_file"
    fi
    
    log INFO "Starting safe edit session for: $target_file"
    
    # Initialize sandbox
    init_sandbox
    
    # Check permissions and warn if needed
    local can_deploy=true
    if ! check_file_permissions "$target_file"; then
        can_deploy=false
        log WARN "Direct deployment will not be possible"
    fi
    
    # Create sandbox copy
    local sandbox_file
    sandbox_file=$(create_sandbox_copy "$target_file")
    
    # Launch editor
    launch_editor "$sandbox_file"
    
    # Post-edit options
    echo ""
    echo "📝 Edit complete. What would you like to do?"
    echo ""
    echo "1) Validate syntax"
    echo "2) Deploy to original location"
    echo "3) Save in warroom for manual deployment"
    echo "4) Discard changes"
    echo ""
    
    while true; do
        read -p "Choose option [1-4]: " choice
        case "$choice" in
            1)
                validate_file "$sandbox_file"
                ;;
            2)
                if [ "$can_deploy" = true ]; then
                    deploy_from_sandbox "$sandbox_file"
                    break
                else
                    log ERROR "Cannot deploy directly due to permission restrictions"
                    echo "Try option 3 (Save in warroom) instead"
                fi
                ;;
            3)
                local warroom_file="$WARROOM_DIR/staging/$(basename "$target_file")"
                run cp "$sandbox_file" "$warroom_file"
                log INFO "Saved to warroom: $warroom_file"
                echo "💡 Manual deployment: sudo cp '$warroom_file' '$target_file'"
                break
                ;;
            4)
                log INFO "Discarding changes"
                break
                ;;
            *)
                echo "Please choose 1-4"
                ;;
        esac
    done
}

# ======== EXECUTION ========
main "$@"
serve() {
  : "${PORT:=8081}"  # dispatcher should set a port; default for safety
  : "${SERVICE_NAME:=unknown}"
  RUNDIR="${HOME}/.clutterbot/run"
  LOGDIR="${HOME}/.clutterbot/log"
  mkdir -p "$RUNDIR" "$LOGDIR"

  PIDFILE="${RUNDIR}/${SERVICE_NAME}.pid"
  LOGFILE="${LOGDIR}/${SERVICE_NAME}.log"

  # If already running, exit 0
  if [ -s "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    echo "[${CB_TS}] ${SERVICE_NAME}: already running on ${PORT}"
    exit 0
  fi

  # Prefer Python simple HTTP health endpoint
  CMD=$(cat <<PY
import http.server, socketserver, json
PORT=${PORT}
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/health'):
            b=json.dumps({"service":"${SERVICE_NAME}","status":"ok"}).encode()
            self.send_response(200); self.send_header('Content-Type','application/json'); self.end_headers(); self.wfile.write(b)
        else:
            self.send_response(200); self.end_headers(); self.wfile.write(b"%s service online")
    def log_message(self, *a): pass
with socketserver.TCPServer(("", PORT), H) as httpd:
    httpd.serve_forever()
PY
)
  nohup python3 -c "$CMD" >>"$LOGFILE" 2>&1 &
  echo $! > "$PIDFILE"
  echo "[${CB_TS}] ${SERVICE_NAME}: started on ${PORT}"
}

case "$1" in
  serve) shift; serve "$@";;
esac
