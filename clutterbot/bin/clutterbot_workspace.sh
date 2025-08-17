#!/usr/bin/env bash
SERVICE_NAME=workspace
# ClutterBot Workspace Manager - bin/clutterbot_workspace.sh
# Industrial virtual workspace with intelligent organization
set -euo pipefail
source "$(dirname "$0")/../lib/cb_common.sh"

readonly VERSION="2.0.0"
readonly SERVICE_NAME="workspace"

# ======== CONFIGURATION ========
readonly WS_DIR="$CB_DATA_DIR/workspace"
readonly REGISTRY="$WS_DIR/.registry"
readonly VIRTUAL_FOLDERS=(
    "Today"
    "Documents/Active_Projects"
    "Documents/PDFs_ToRead" 
    "Documents/Spreadsheets"
    "Media/Recent_Photos"
    "Media/Videos_ToWatch"
    "Code/Current_Work"
    "Downloads/Fresh_Files"
    "Quick_Access"
    "Archive"
)

usage() {
cat <<EOF
🏢 ClutterBot Workspace Manager v$VERSION
Virtual organization without the risk.

Usage: $0 [COMMAND] [OPTIONS]

Commands:
  enter                       - Open workspace in file manager
  add <file>                  - Add file to workspace with smart categorization
  focus <folder>              - Focus on specific virtual folder  
  status                      - Show workspace overview
  populate                    - Auto-populate with recent files
  snapshot                    - Create timestamped workspace snapshot
  cleanup                     - Remove broken symlinks
  finish                      - Finish session & offer to organize real files

Options:
  --beacon [PORT]             - Run as micro-service (default: 8082)
  --auto-categorize           - Enable automatic smart categorization
  --dry-run                   - Preview actions without execution
  --version                   - Show version information
  --help                      - Show this help

Virtual Folders:
  📂 Today                    - Current session files
  📂 Documents/Active_Projects - Working documents
  📂 Media/Recent_Photos      - Images from last week
  📂 Code/Current_Work        - Active development files
  📂 Quick_Access            - Frequently needed files

Examples:
  $0 enter                    # Open virtual desktop
  $0 add report.pdf           # Add with smart categorization
  $0 focus Code              # Open just code folder
  $0 finish                   # Organize real files based on workspace
EOF
}

# ======== WORKSPACE INITIALIZATION ========
init_workspace() {
    log INFO "Initializing virtual workspace"
    
    # Create workspace directory structure
    run mkdir -p "$WS_DIR"
    
    # Create virtual folder structure
    for folder in "${VIRTUAL_FOLDERS[@]}"; do
        run mkdir -p "$WS_DIR/$folder"
    done
    
    # Initialize registry
    touch "$REGISTRY"
    
    log INFO "Workspace initialized at: $WS_DIR"
}

# ======== SMART CATEGORIZATION ========
auto_categorize_file() {
    local file="$1"
    local filename
    filename="$(basename "$file")"
    local extension="${filename##*.}"
    extension=$(echo "$extension" | tr '[:upper:]' '[:lower:]')
    
    # Check file age for recent categorization
    local file_age_days=0
    if [ -f "$file" ]; then
        file_age_days=$(( ($(date +%s) - $(stat -f %m "$file" 2>/dev/null || stat -c %Y "$file" 2>/dev/null || echo 0)) / 86400 ))
    fi
    
    case "$extension" in
        pdf)
            if [ "$file_age_days" -le 3 ]; then
                echo "Documents/PDFs_ToRead"
            else
                echo "Documents/Active_Projects"
            fi
            ;;
        doc|docx|odt|txt|md)
            echo "Documents/Active_Projects"
            ;;
        xls|xlsx|csv|ods)
            echo "Documents/Spreadsheets"
            ;;
        jpg|jpeg|png|gif|bmp|webp)
            if [ "$file_age_days" -le 7 ]; then
                echo "Media/Recent_Photos"
            else
                echo "Archive"
            fi
            ;;
        mp4|mkv|avi|mov|wmv|webm)
            echo "Media/Videos_ToWatch"
            ;;
        py|js|sh|html|css|java|cpp|c|go|rs)
            echo "Code/Current_Work"
            ;;
        zip|tar|gz|bz2|xz|deb|rpm|dmg)
            echo "Downloads/Fresh_Files"
            ;;
        *)
            # Check if it's a recently modified file
            if [ "$file_age_days" -le 1 ]; then
                echo "Today"
            else
                echo "Quick_Access"
            fi
            ;;
    esac
}

# ======== FILE MANAGEMENT ========
add_to_workspace() {
    local source_file="$1"
    local target_folder="${2:-}"
    
    # Resolve to absolute path
    if [[ "$source_file" != /* ]]; then
        source_file="$(pwd)/$source_file"
    fi
    
    # Check if file exists
    if [ ! -e "$source_file" ]; then
        die "File not found: $source_file"
    fi
    
    # Auto-categorize if no folder specified
    if [ -z "$target_folder" ] && [ "${CB_AUTO_CATEGORIZE:-true}" = "true" ]; then
        target_folder=$(auto_categorize_file "$source_file")
        log INFO "Auto-categorized to: $target_folder"
    fi
    
    target_folder="${target_folder:-Today}"
    local target_dir="$WS_DIR/$target_folder"
    local filename
    filename="$(basename "$source_file")"
    local target_path="$target_dir/$filename"
    
    # Create target directory if needed
    run mkdir -p "$target_dir"
    
    # Handle duplicate filenames
    local counter=1
    local base_name="${filename%.*}"
    local extension="${filename##*.}"
    
    while [ -e "$target_path" ]; do
        if [ "$base_name" = "$extension" ]; then
            # No extension
            target_path="$target_dir/${base_name}_${counter}"
        else
            target_path="$target_dir/${base_name}_${counter}.${extension}"
        fi
        counter=$((counter + 1))
    done
    
    # Create symlink
    run ln -sf "$source_file" "$target_path"
    
    # Register in workspace registry
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    echo "$target_path|$source_file|$timestamp|$target_folder" >> "$REGISTRY"
    
    log INFO "Added to workspace: $(basename "$target_path") -> $target_folder"
}

# ======== WORKSPACE NAVIGATION ========
enter_workspace() {
    init_workspace
    
    log INFO "Opening workspace: $WS_DIR"
    
    # Try to open in file manager
    if [ -n "${DISPLAY:-}" ]; then
        # Linux with GUI
        if command -v xdg-open >/dev/null; then
            xdg-open "$WS_DIR" 2>/dev/null || true
        elif command -v nautilus >/dev/null; then
            nautilus "$WS_DIR" 2>/dev/null & 
        elif command -v thunar >/dev/null; then
            thunar "$WS_DIR" 2>/dev/null &
        fi
    elif [ "$(uname)" = "Darwin" ]; then
        # macOS
        open "$WS_DIR"
    elif [ -n "${TERMUX_VERSION:-}" ]; then
        # Termux
        termux-open "$WS_DIR" 2>/dev/null || true
    fi
    
    echo "🌐 Virtual workspace active: $WS_DIR"
    echo ""
    echo "Virtual folders available:"
    for folder in "${VIRTUAL_FOLDERS[@]}"; do
        local count
        count=$(find "$WS_DIR/$folder" -type l 2>/dev/null | wc -l)
        if [ "$count" -gt 0 ]; then
            printf "  📂 %-25s (%d files)\n" "$folder" "$count"
        else
            printf "  📂 %-25s (empty)\n" "$folder"
        fi
    done
}

focus_folder() {
    local folder_name="$1"
    local folder_path="$WS_DIR/$folder_name"
    
    # Find matching folder (case insensitive)
    local found_folder=""
    for vfolder in "${VIRTUAL_FOLDERS[@]}"; do
        if [[ "$(echo "$vfolder" | tr '[:upper:]' '[:lower:]')" == *"$(echo "$folder_name" | tr '[:upper:]' '[:lower:]')"* ]]; then
            found_folder="$vfolder"
            break
        fi
    done
    
    if [ -z "$found_folder" ]; then
        log ERROR "Folder not found: $folder_name"
        echo "Available folders:"
        printf '  📂 %s\n' "${VIRTUAL_FOLDERS[@]}"
        return 1
    fi
    
    folder_path="$WS_DIR/$found_folder"
    run mkdir -p "$folder_path"
    
    log INFO "Focusing on: $found_folder"
    
    # Open specific folder
    if [ -n "${DISPLAY:-}" ] && command -v xdg-open >/dev/null; then
        xdg-open "$folder_path"
    elif [ "$(uname)" = "Darwin" ]; then
        open "$folder_path"
    else
        echo "📂 Folder path: $folder_path"
        ls -la "$folder_path"
    fi
}

# ======== STATUS AND MONITORING ========
show_workspace_status() {
    echo "📊 ClutterBot Workspace Status"
    echo "==============================="
    echo ""
    
    local total_files=0
    
    for folder in "${VIRTUAL_FOLDERS[@]}"; do
        local folder_path="$WS_DIR/$folder"
        if [ -d "$folder_path" ]; then
            local file_count
            file_count=$(find "$folder_path" -type l 2>/dev/null | wc -l)
            if [ "$file_count" -gt 0 ]; then
                printf "📂 %-25s %3d files\n" "$folder" "$file_count"
                total_files=$((total_files + file_count))
            fi
        fi
    done
    
    echo ""
    echo "🔗 Total workspace files: $total_files"
    
    # Show recent activity
    if [ -f "$REGISTRY" ] && [ -s "$REGISTRY" ]; then
        echo ""
        echo "📈 Recent activity:"
        tail -5 "$REGISTRY" | while IFS='|' read -r target_path source_file timestamp folder; do
            printf "  %s - %s -> %s\n" "$timestamp" "$(basename "$source_file")" "$folder"
        done
    fi
}

# ======== AUTO-POPULATION ========
populate_recent_files() {
    log INFO "Auto-populating workspace with recent files"
    
    # Common directories to scan
    local search_dirs=()
    
    # Add common directories if they exist
    for dir in "$HOME/Downloads" "$HOME/Documents" "$HOME/Desktop" "$HOME/Pictures"; do
        [ -d "$dir" ] && search_dirs+=("$dir")
    done
    
    local files_added=0
    for search_dir in "${search_dirs[@]}"; do
        # Find files modified in last 3 days, limit to 10 per directory
        while IFS= read -r -d '' file; do
            # Skip if already in workspace
            if ! grep -q "$file" "$REGISTRY" 2>/dev/null; then
                add_to_workspace "$file" >/dev/null 2>&1
                files_added=$((files_added + 1))
            fi
        done < <(find "$search_dir" -maxdepth 2 -type f -mtime -3 -print0 2>/dev/null | head -z -10)
    done
    
    log INFO "Auto-populated with $files_added recent files"
}

# ======== CLEANUP AND MAINTENANCE ========
cleanup_workspace() {
    log INFO "Cleaning workspace..."
    
    local broken_links=0
    local cleaned_registry_lines=0
    
    # Remove broken symlinks
    find "$WS_DIR" -type l ! -exec test -e {} \; -print0 2>/dev/null | while IFS= read -r -d '' link; do
        log INFO "Removing broken link: $(basename "$link")"
        run rm "$link"
        broken_links=$((broken_links + 1))
    done
    
    # Clean registry
    if [ -f "$REGISTRY" ]; then
        while IFS='|' read -r target_path source_file timestamp folder; do
            if [ ! -f "$source_file" ] || [ ! -L "$target_path" ]; then
                # Remove invalid entries
                cleaned_registry_lines=$((cleaned_registry_lines + 1))
            else
                # Keep valid entries
                echo "$target_path|$source_file|$timestamp|$folder"
            fi
        done < "$REGISTRY" > "$REGISTRY.tmp"
        
        run mv "$REGISTRY.tmp" "$REGISTRY"
    fi
    
    log INFO "Cleanup complete: $broken_links broken links, $cleaned_registry_lines registry entries cleaned"
}

# ======== SNAPSHOT SYSTEM ========
create_workspace_snapshot() {
    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)"
    local snapshot_dir="$WS_DIR/../snapshots/$timestamp"
    
    run mkdir -p "$snapshot_dir"
    
    # Copy workspace structure and registry
    run cp -R "$WS_DIR"/* "$snapshot_dir/"
    run cp "$REGISTRY" "$snapshot_dir/.registry"
    
    log INFO "Workspace snapshot created: $snapshot_dir"
    echo "📸 Snapshot saved: $snapshot_dir"
}

# ======== SESSION MANAGEMENT ========
finish_session() {
    echo ""
    echo "🎯 Finishing workspace session..."
    echo ""
    echo "Would you like to:"
    echo "1) Organize real files based on workspace structure"
    echo "2) Create snapshot and keep workspace as-is"
    echo "3) Clean workspace but keep files in original locations"
    echo "4) Exit without changes"
    echo ""
    
    while true; do
        read -p "Choose option [1-4]: " choice
        case "$choice" in
            1)
                organize_real_files
                break
                ;;
            2)
                create_workspace_snapshot
                break
                ;;
            3)
                cleanup_workspace
                break
                ;;
            4)
                log INFO "Session finished without changes"
                break
                ;;
            *)
                echo "Please choose 1-4"
                ;;
        esac
    done
}

organize_real_files() {
    echo "⚠️  This will create real directories and move files!"
    echo "Current workspace organization will be applied to actual filesystem."
    echo ""
    read -p "Continue? [y/N]: " confirm
    
    if [[ ! "$confirm" =~ ^[yY]$ ]]; then
        log INFO "File organization cancelled"
        return
    fi
    
    local base_dir="$HOME/Organized"
    log INFO "Organizing files to: $base_dir"
    
    # Create organized directory structure
    for folder in "${VIRTUAL_FOLDERS[@]}"; do
        run mkdir -p "$base_dir/$folder"
    done
    
    # Move files based on workspace organization
    while IFS='|' read -r target_path source_file timestamp folder; do
        if [ -f "$source_file" ] && [ -L "$target_path" ]; then
            local dest_dir="$base_dir/$folder"
            local filename
            filename="$(basename "$source_file")"
            
            log INFO "Moving: $source_file -> $dest_dir/$filename"
            run mv "$source_file" "$dest_dir/$filename"
        fi
    done < "$REGISTRY"
    
    log INFO "✅ File organization complete: $base_dir"
}

# ======== MAIN COMMAND HANDLER ========
main() {
    local cmd="${1:-}"
    shift || true
    
    case "$cmd" in
        --beacon)
            start_beacon "$SERVICE_NAME" "${1:-8082}"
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
        --auto-categorize)
            CB_AUTO_CATEGORIZE=true
            # Continue to next command
            main "$@"
            ;;
        --dry-run)
            CB_DRY_RUN=true
            # Continue to next command
            main "$@"
            ;;
        enter|open)
            enter_workspace
            ;;
        add)
            [ $# -eq 0 ] && die "Missing file argument for add command"
            add_to_workspace "$1" "${2:-}"
            ;;
        focus)
            [ $# -eq 0 ] && die "Missing folder argument for focus command"
            focus_folder "$1"
            ;;
        status)
            show_workspace_status
            ;;
        populate)
            populate_recent_files
            ;;
        snapshot)
            create_workspace_snapshot
            ;;
        cleanup)
            cleanup_workspace
            ;;
        finish)
            finish_session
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
