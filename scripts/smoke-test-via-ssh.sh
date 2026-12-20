#!/usr/bin/env bash
# Verifies the app locally on EC2 over the already-verified SSH connection.
# This avoids opening the application port to the public internet for the CI job.
set -Eeuo pipefail

: "${EC2_HOST:?Set EC2_HOST}"
: "${EC2_USER:?Set EC2_USER}"
: "${SSH_PRIVATE_KEY:?Set SSH_PRIVATE_KEY to the private-key file path}"
: "${SSH_KNOWN_HOSTS:?Set SSH_KNOWN_HOSTS to the known_hosts file path}"

SSH_DIR="${HOME}/.ssh"
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
cp "$SSH_KNOWN_HOSTS" "$SSH_DIR/known_hosts"
chmod 600 "$SSH_DIR/known_hosts"
chmod 400 "$SSH_PRIVATE_KEY"

ssh -i "$SSH_PRIVATE_KEY" \
  -o BatchMode=yes \
  -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$SSH_DIR/known_hosts" \
  -o ConnectTimeout=15 \
  "${EC2_USER}@${EC2_HOST}" \
  'curl --fail --silent --show-error http://127.0.0.1:8000/health'
echo
echo "Remote health check passed."
