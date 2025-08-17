#!/bin/bash
# Orchestrator Clean Service Wrapper

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT=${2:-9001}

echo "[$(date '+%Y-%m-%d %H:%M:%S')] orchestrator: Starting Orchestrator beacon service on port $PORT"

# Start the Python service
cd "$SCRIPT_DIR"
python3 main.py &
SERVICE_PID=$!

echo "🧠 Orchestrator service started (PID: $SERVICE_PID)"
echo "🌐 Service URL: http://localhost:$PORT"
echo "🔍 Health check: http://localhost:$PORT/health"
echo "❌ Use Ctrl+C to stop service"

# Register with beacon discovery (if available)
sleep 2
if curl -s "http://localhost:8080/register" -X POST -H "Content-Type: application/json" \
   -d "{\"name\": \"orchestrator\", \"url\": \"http://localhost:$PORT\"}" > /dev/null 2>&1; then
    echo "✅ Registered with beacon discovery"
else
    echo "⚠️ Could not register with beacon discovery"
fi

# Wait for the service
wait $SERVICE_PID
