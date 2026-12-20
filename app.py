"""Small Flask service used by the Jenkins-to-GitLab migration lab."""

import os
import socket

from flask import Flask, jsonify

app = Flask(__name__)


def app_version() -> str:
    return os.getenv("APP_VERSION", "local")


@app.get("/")
def home():
    return jsonify(
        message="Hello from the Python application deployed by CI/CD.",
        version=app_version(),
        hostname=socket.gethostname(),
    )


@app.get("/health")
def health():
    return jsonify(status="UP", version=app_version()), 200


if __name__ == "__main__":
    # Development only. The EC2 systemd service uses Gunicorn.
    app.run(host="0.0.0.0", port=8000)
