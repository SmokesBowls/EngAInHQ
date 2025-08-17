Council of 5 is PARKED here for HQ. Nothing is running.

When ready to try it locally (optional):
  # Only if you need Python deps later:
  #   python3 -m venv "$HOME/.engainhq/.venv_hq"
  #   source "$HOME/.engainhq/.venv_hq/bin/activate"
  #   python -m pip install --upgrade pip
  #   python -m pip install flask requests

  export PYTHONPATH="$HOME/.engainhq/services/beacon_discovery/lib:$HOME/.engainhq/services/council_of_5/lib:$PYTHONPATH"
  python "$HOME/.engainhq/services/council_of_5/lib/council_beacon.py" --host 0.0.0.0 --port 7003

Health check:
  curl -s http://127.0.0.1:7003/health

Autopsy (from HQ):
  python3 "$HOME/.engainhq/tools/autopsy.py" --probe-services
  python3 "$HOME/.engainhq/tools/autopsy.py" --output-caps > "$HOME/.engainhq/ENGAINHQ_CAPS.md"
