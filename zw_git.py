# zw_git.py
import sys, yaml, subprocess

with open(sys.argv[1]) as f:
    data = yaml.safe_load(f)

intent = list(data.keys())[0]
cfg = data[intent]

if cfg["action"] == "commit_and_push":
    subprocess.run(["git", "add", "."])
    subprocess.run(["git", "commit", "-m", cfg["message"]])
    subprocess.run(["git", "push", "--set-upstream", cfg["upstream"], cfg["branch"]])
