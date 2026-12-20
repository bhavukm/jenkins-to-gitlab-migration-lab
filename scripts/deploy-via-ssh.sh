#!/usr/bin/env bash
# Shared by Jenkins and GitLab CI. Transfers one immutable release artifact
# and asks the target EC2 instance to install it through a root-owned script.
set -Eeuo pipefail

: "${EC2_HOST:?Set EC2_HOST to the EC2 DNS name or IP address}"
: "${EC2_USER:?Set EC2_USER to the restricted deployment account}"
: "${SSH_PRIVATE_KEY:?Set SSH_PRIVATE_KEY to the private-key file path}"
: "${SSH_KNOWN_HOSTS:?Set SSH_KNOWN_HOSTS to the known_hosts file path}"
: "${RELEASE_ID:?Set RELEASE_ID to a short Git commit SHA}"
: "${ARCHIVE_PATH:?Set ARCHIVE_PATH to the packaged tar.gz path}"

if [[ ! "$RELEASE_ID" =~ ^[a-f0-9]{7,40}$ ]]; then
  echo "RELEASE_ID must be a 7-40 character lowercase hexadecimal Git SHA." >&2
  exit 2
fi

if [[ ! -f "$SSH_PRIVATE_KEY" || ! -f "$SSH_KNOWN_HOSTS" ]]; then
  echo "SSH private key and known_hosts files must both exist." >&2
  exit 2
fi
if [[ ! -f "$ARCHIVE_PATH" || ! -f "${ARCHIVE_PATH}.sha256" ]]; then
  echo "Package and checksum file were not found." >&2
  exit 2
fi

SSH_DIR="${HOME}/.ssh"
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
cp "$SSH_KNOWN_HOSTS" "$SSH_DIR/known_hosts"
chmod 600 "$SSH_DIR/known_hosts"
chmod 400 "$SSH_PRIVATE_KEY"

REMOTE_ARCHIVE="/tmp/python-demo-${RELEASE_ID}.tar.gz"
SSH_OPTS=(
  -i "$SSH_PRIVATE_KEY"
  -o BatchMode=yes
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=yes
  -o UserKnownHostsFile="$SSH_DIR/known_hosts"
  -o ConnectTimeout=15
)

scp "${SSH_OPTS[@]}" "$ARCHIVE_PATH" "${EC2_USER}@${EC2_HOST}:${REMOTE_ARCHIVE}"
scp "${SSH_OPTS[@]}" "${ARCHIVE_PATH}.sha256" "${EC2_USER}@${EC2_HOST}:${REMOTE_ARCHIVE}.sha256"
ssh "${SSH_OPTS[@]}" "${EC2_USER}@${EC2_HOST}" \
  "sudo /usr/local/sbin/deploy-python-demo '${RELEASE_ID}' '${REMOTE_ARCHIVE}'"

echo "Deployment command completed for release ${RELEASE_ID}."
