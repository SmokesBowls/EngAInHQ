tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh
🤖 ClutterBot System v2.0.0
Industrial AI-Powered Workspace Intelligence

Usage: ./clutterbot.sh [SERVICE] [ARGS...] | [SYSTEM_COMMAND]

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
  ./clutterbot.sh sandbox script.sh           # Edit file safely
  ./clutterbot.sh workspace enter             # Open virtual workspace
  ./clutterbot.sh butler welcome              # AI welcome routine
  ./clutterbot.sh start                       # Start all services
  ./clutterbot.sh status                      # Check system status

Service Details:
  butler - 🤵 AI-powered assistance and project orchestration
  sandbox - 🧪 Safe file editing in isolated environments
  workspace - 🏢 Virtual workspace organization without risk

For service-specific help: ./clutterbot.sh [SERVICE] --help
tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh --version
./clutterbot.sh --config
./clutterbot.sh status
./clutterbot.sh health
ClutterBot System v2.0.0
Industrial AI-Powered Workspace Intelligence
⚙️ ClutterBot Configuration
==========================

Installation Root: .
Data Directory: /home/tran/.clutterbot/data
Configuration File: /home/tran/.clutterbot/etc/cb.conf
Log Directory: /home/tran/.clutterbot/log
Runtime Directory: /home/tran/.clutterbot/run

📄 Current Configuration:
   CB_DEFAULT_EDITOR="nano"
   CB_AUTO_BACKUP=true
   CB_LOG_LEVEL=INFO
   CB_BEACON_DISCOVERY=true
   CB_WORKSPACE_AUTO_POPULATE=false
🤖 ClutterBot System Status
==========================

Installation: .
Version: 2.0.0
Configuration: /home/tran/.clutterbot/etc/cb.conf

📊 Service Status:
   butler       ✅ Available
   sandbox      ✅ Available
   workspace    ✅ Available

💾 System Resources:
   Installation Size: 124K
   Data Usage: 16K

📈 Recent Activity:
   No recent activity
🏥 ClutterBot System Health Check
================================

📊 Health Check Results:

✅ OK:
   Service OK: butler
   Service OK: sandbox
   Service OK: workspace

🎉 All systems healthy!
tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh start
./clutterbot.sh status     # verify they're running
./clutterbot.sh stop
./clutterbot.sh status     # verify they're stopped
[2025-08-11 05:24:09] clutterbot-dispatcher: Starting all ClutterBot services in beacon mode
🚀 Starting ClutterBot System...

Starting butler on port 8083...
[2025-08-11 05:24:09] clutterbot-dispatcher: Started butler service on port 8083
Starting sandbox on port 8081...
[2025-08-11 05:24:10] clutterbot-dispatcher: Failed to start sandbox service
Starting workspace on port 8082...
[2025-08-11 05:24:11] clutterbot-dispatcher: Failed to start workspace service

✅ Services Started:
   🚀 butler:8083

❌ Failed to Start:
   💥 sandbox
   💥 workspace

🌐 System Dashboard: http://localhost:8081
💡 Use './clutterbot.sh stop' to shutdown all services
🤖 ClutterBot System Status
==========================

Installation: .
Version: 2.0.0
Configuration: /home/tran/.clutterbot/etc/cb.conf

📊 Service Status:
   butler       ✅ Available
   sandbox      ✅ Available
   workspace    ✅ Available

💾 System Resources:
   Installation Size: 124K
   Data Usage: 16K

📈 Recent Activity:
   No recent activity
[2025-08-11 05:24:12] clutterbot-dispatcher: Stopping all ClutterBot services
🛑 Stopping ClutterBot System...


ℹ️  No running services found
🤖 ClutterBot System Status
==========================

Installation: .
Version: 2.0.0
Configuration: /home/tran/.clutterbot/etc/cb.conf

📊 Service Status:
   butler       ✅ Available
   sandbox      ✅ Available
   workspace    ✅ Available

💾 System Resources:
   Installation Size: 124K
   Data Usage: 16K

📈 Recent Activity:
   No recent activity
tran@tran-XPS-8910:~/.engainhq/clutterbot$ echo "Hello Sandbox" > testfile.txt
./clutterbot.sh sandbox testfile.txt
[2025-08-11 05:24:24] clutterbot-dispatcher: Executing: sandbox testfile.txt
/home/tran/.engainhq/clutterbot/bin/../lib/cb_common.sh: line 84: SERVICE_NAME: unbound variable
tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh workspace enter
[2025-08-11 05:24:40] clutterbot-dispatcher: Executing: workspace enter
/home/tran/.engainhq/clutterbot/bin/../lib/cb_common.sh: line 84: SERVICE_NAME: unbound variable
tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh butler welcome
./clutterbot.sh butler help
./clutterbot.sh butler "remind me to fix the beacon service"
[2025-08-11 05:25:10] clutterbot-dispatcher: Executing: butler welcome
🏠 Welcome back!

🎶 Would you like me to set the mood for evening?
   🎷 Jazz playlist, 🌙 dark mode
   Apply this mood? (Y/n): y
🔇 Audio player not found - install mpv, mplayer, or sox
/home/tran/.engainhq/clutterbot/bin/clutterbot_butler.sh: line 119: set_terminal_theme: command not found
🎵 Applied evening mood settings

📊 Active Sandbox Environments:
   (No active sandboxes)

[2025-08-11 05:25:14] clutterbot-dispatcher: Executing: butler help
/home/tran/.engainhq/clutterbot/bin/clutterbot_butler.sh: line 35: setup_mood_profiles: command not found
🤖 ClutterBot Digital Butler System

Commands:
  clutterbot welcome          - Welcome back routine
  clutterbot sandbox ...      - Sandbox management
  clutterbot mood <setting>   - Set ambient mood
  clutterbot index            - Start background indexing
  clutterbot done             - End work session

🏠 Your complete digital ecosystem manager
[2025-08-11 05:25:14] clutterbot-dispatcher: Executing: butler remind me to fix the beacon service
/home/tran/.engainhq/clutterbot/bin/clutterbot_butler.sh: line 35: setup_mood_profiles: command not found
🤖 ClutterBot Digital Butler System

Commands:
  clutterbot welcome          - Welcome back routine
  clutterbot sandbox ...      - Sandbox management
  clutterbot mood <setting>   - Set ambient mood
  clutterbot index            - Start background indexing
  clutterbot done             - End work session

🏠 Your complete digital ecosystem manager
tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh install   # runs setup (won’t hurt if already installed)
./clutterbot.sh update    # pulls updates for components
./clutterbot.sh logs      # shows recent system logs
🔧 ClutterBot System Installation
================================

[2025-08-11 05:25:29] clutterbot-dispatcher: Installing/updating ClutterBot system
[2025-08-11 05:25:29] clutterbot-dispatcher: EXEC: chmod +x ./bin/clutterbot_butler.sh
✅ Made executable: clutterbot_butler.sh
[2025-08-11 05:25:29] clutterbot-dispatcher: EXEC: chmod +x ./bin/clutterbot_sandbox.sh
✅ Made executable: clutterbot_sandbox.sh
[2025-08-11 05:25:29] clutterbot-dispatcher: EXEC: chmod +x ./bin/clutterbot_workspace.sh
✅ Made executable: clutterbot_workspace.sh

💡 Optional: Add ClutterBot to your PATH
   Add to ~/.bashrc or ~/.zshrc:
   export PATH=".:$PATH"

🎉 Installation complete!
[2025-08-11 05:25:29] clutterbot-dispatcher: Installation completed successfully
Unknown service: update

Available services: butler sandbox workspace
📜 ClutterBot System Logs
========================

tran@tran-XPS-8910:~/.engainhq/clutterbot$ ./clutterbot.sh --beacon
[2025-08-11 05:25:53] clutterbot-dispatcher: Starting all ClutterBot services in beacon mode
🚀 Starting ClutterBot System...

Starting butler on port 8083...
[2025-08-11 05:25:53] clutterbot-dispatcher: Started butler service on port 8083
Starting sandbox on port 8081...
[2025-08-11 05:25:54] clutterbot-dispatcher: Failed to start sandbox service
Starting workspace on port 8082...
[2025-08-11 05:25:55] clutterbot-dispatcher: Failed to start workspace service

✅ Services Started:
   🚀 butler:8083

❌ Failed to Start:
   💥 sandbox
   💥 workspace

🌐 System Dashboard: http://localhost:8081
💡 Use './clutterbot.sh stop' to shutdown all services
tran@tran-XPS-8910:~/.engainhq/clutterbot$ 

