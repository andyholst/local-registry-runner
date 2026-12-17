#!/usr/bin/env bash
# Register this machine as a GitHub Actions self-hosted runner.
# Usage: ./scripts/register_runner.sh owner/repo   (needs GH_TOKEN with actions:read)
set -euo pipefail

REPO_ARG="${1:?usage: register_runner.sh owner/repo}"
RUNNER_HOME="${RUNNER_HOME:-$HOME/actions-runner}"
RUNNER_NAME="${RUNNER_NAME:-$(hostname)-gpu}"
LABELS="${LABELS:-self-hosted,linux,x64,docker,gpu}"

export GH_TOKEN="${GH_TOKEN:-$(gh auth token)}"
echo "${GH_TOKEN}" | grep -q . || { echo "no GH_TOKEN"; exit 1; }

if [ ! -d "$RUNNER_HOME" ]; then
  mkdir -p "$RUNNER_HOME"
  url=$(curl -sf -H "Authorization: Bearer ${GH_TOKEN}" \
    "https://api.github.com/repos/actions/runner" | jq -r .tag_name)
  ver="${url#v}"
  curl -sfL "https://github.com/actions/runner/releases/download/${url}/actions-runner-linux-x64-${ver}.tar.gz" \
    | tar xz -C "$RUNNER_HOME"

fi

token=$(curl -sf -X POST -H "Authorization: Bearer ${GH_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/${REPO_ARG}/actions/runners/registration-token" | jq -r .token)

# Remove a stale registration for this name if present, then register fresh.
cd "$RUNNER_HOME"
./config.sh --remove --url "https://github.com/${REPO_ARG}" --unattended >/dev/null 2>&1 || true
./config.sh --url "https://github.com/${REPO_ARG}" --token "$token" \
  --name "$RUNNER_NAME" --labels "$LABELS" --unattended

# Install the service. This runs on the RUNNER machine (not the registry box).
# Needs sudo there; falls back to plain manual startup if sudo is unavailable.
if sudo -n true 2>/dev/null; then
  sudo "$RUNNER_HOME/svc.sh" install "${USER:-$(id -un)}"
  sudo "$RUNNER_HOME/svc.sh" start
  echo "systemd service installed and started"
else
  echo "no passwordless sudo on this host — start the runner manually instead:"
  echo "  cd $RUNNER_HOME && nohup ./runsvc.sh &"
  echo "  (or a systemd user unit whose ExecStart is $RUNNER_HOME/runsvc.sh)"
fi
echo "registered ${RUNNER_NAME} to ${REPO_ARG} with labels ${LABELS}"
