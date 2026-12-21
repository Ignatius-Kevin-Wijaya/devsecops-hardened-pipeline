import subprocess
from flask import Flask

app = Flask(__name__)


@app.route("/status")
def check_status():
    # ok: command-injection-from-request
    result = subprocess.run(["systemctl", "status", "nginx"], capture_output=True, text=True, check=False)
    return result.stdout


@app.route("/uptime")
def check_uptime():
    # ok: command-injection-from-request
    result = subprocess.run(["uptime"], capture_output=True, text=True, check=False)
    return result.stdout


@app.route("/disk")
def check_disk():
    # ok: command-injection-from-request
    result = subprocess.run(["df", "-h"], capture_output=True, text=True, check=False)
    return result.stdout
