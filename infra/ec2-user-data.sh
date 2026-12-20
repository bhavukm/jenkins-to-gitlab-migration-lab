#!/usr/bin/env bash
# Amazon Linux 2023 user-data bootstrap for the demo application host.
# User-data runs as root on first boot. It does NOT add an SSH public key.
set -Eeuo pipefail

dnf install -y python3.12 python3.12-pip curl tar

if ! id python-demo >/dev/null 2>&1; then
  useradd --system --create-home --home-dir /opt/python-demo \
    --shell /sbin/nologin python-demo
fi
if ! id ci-deploy >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash ci-deploy
fi

install -d -o root -g root -m 0755 /opt/python-demo
install -d -o root -g root -m 0755 /opt/python-demo/releases

cat >/etc/systemd/system/python-demo.service <<'UNIT'
[Unit]
Description=Python demo application (Gunicorn)
After=network.target

[Service]
Type=simple
User=python-demo
Group=python-demo
WorkingDirectory=/opt/python-demo/current
EnvironmentFile=-/opt/python-demo/current/release.env
ExecStart=/opt/python-demo/current/.venv/bin/gunicorn --bind 0.0.0.0:8000 --workers 2 app:app
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true

[Install]
WantedBy=multi-user.target
UNIT

cat >/usr/local/sbin/deploy-python-demo <<'DEPLOY'
#!/usr/bin/env bash
set -Eeuo pipefail

RELEASE_ID="${1:?release id required}"
ARCHIVE_PATH="${2:?archive path required}"

if [[ ! "$RELEASE_ID" =~ ^[a-f0-9]{7,40}$ ]]; then
  echo "Invalid release id." >&2
  exit 2
fi
EXPECTED_ARCHIVE="/tmp/python-demo-${RELEASE_ID}.tar.gz"
if [[ "$ARCHIVE_PATH" != "$EXPECTED_ARCHIVE" || ! -f "$ARCHIVE_PATH" ]]; then
  echo "Unexpected or missing archive path." >&2
  exit 2
fi
if [[ ! -f "${ARCHIVE_PATH}.sha256" ]]; then
  echo "Missing checksum file." >&2
  exit 2
fi

EXPECTED_SHA256="$(cat "${ARCHIVE_PATH}.sha256")"
ACTUAL_SHA256="$(sha256sum "$ARCHIVE_PATH" | awk '{print $1}')"
if [[ ! "$EXPECTED_SHA256" =~ ^[a-f0-9]{64}$ || "$EXPECTED_SHA256" != "$ACTUAL_SHA256" ]]; then
  echo "Archive checksum validation failed." >&2
  exit 2
fi

BASE_DIR="/opt/python-demo"
RELEASE_DIR="${BASE_DIR}/releases/${RELEASE_ID}"
PREVIOUS_TARGET="$(readlink -f "${BASE_DIR}/current" 2>/dev/null || true)"

if [[ -e "$RELEASE_DIR" ]]; then
  echo "Release ${RELEASE_ID} already exists; refusing to overwrite it." >&2
  exit 2
fi

install -d -o python-demo -g python-demo -m 0755 "$RELEASE_DIR"
tar --no-same-owner -xzf "$ARCHIVE_PATH" -C "$RELEASE_DIR"
python3.12 -m venv "${RELEASE_DIR}/.venv"
"${RELEASE_DIR}/.venv/bin/pip" install --disable-pip-version-check --no-cache-dir \
  -r "${RELEASE_DIR}/requirements.txt"
printf 'APP_VERSION=%s\n' "$RELEASE_ID" >"${RELEASE_DIR}/release.env"
chown -R python-demo:python-demo "$RELEASE_DIR"

ln -s "$RELEASE_DIR" "${BASE_DIR}/current.new"
mv -Tf "${BASE_DIR}/current.new" "${BASE_DIR}/current"
systemctl restart python-demo

for attempt in $(seq 1 15); do
  if curl --fail --silent http://127.0.0.1:8000/health >/dev/null; then
    rm -f "$ARCHIVE_PATH" "${ARCHIVE_PATH}.sha256"
    echo "Release ${RELEASE_ID} is healthy."
    exit 0
  fi
  sleep 2
done

# Roll back the current symlink when the new release does not become healthy.
if [[ -n "$PREVIOUS_TARGET" && -d "$PREVIOUS_TARGET" ]]; then
  ln -s "$PREVIOUS_TARGET" "${BASE_DIR}/current.rollback"
  mv -Tf "${BASE_DIR}/current.rollback" "${BASE_DIR}/current"
  systemctl restart python-demo || true
fi

echo "Release ${RELEASE_ID} failed its health check; rollback attempted." >&2
exit 1
DEPLOY

chmod 0755 /usr/local/sbin/deploy-python-demo
chown root:root /usr/local/sbin/deploy-python-demo

cat >/etc/sudoers.d/python-demo-deploy <<'SUDOERS'
ci-deploy ALL=(root) NOPASSWD: /usr/local/sbin/deploy-python-demo *
SUDOERS
chmod 0440 /etc/sudoers.d/python-demo-deploy
visudo -cf /etc/sudoers.d/python-demo-deploy

systemctl daemon-reload
systemctl enable python-demo

echo "EC2 bootstrap completed. Add the dedicated CI public key to /home/ci-deploy/.ssh/authorized_keys."
