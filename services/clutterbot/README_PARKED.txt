ClutterBot is PARKED here for HQ.
Nothing is running. When ready to test:

PYTHONPATH="$HOME/.engainhq/services/beacon_discovery/lib:$HOME/.engainhq/services/clutterbot/lib" \
python3 "$HOME/.engainhq/services/clutterbot/lib/clutterbot_beacon.py" --host 0.0.0.0 --port 8000

Health check:
  curl -s http://127.0.0.1:8000/health
