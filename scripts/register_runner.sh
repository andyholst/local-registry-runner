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
  curl -sfL "https://github.com/actions/runner/releases/download/${url}/actions-runner-linux-x64-${url#\#}.tar.gz" \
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

# systemd service (svc.sh install needs root; svc.sh start then runs it as the user)
sudo "$RUNNER_HOME/svc.sh" install "${USER:-asimov}"
sudo "$RUNNER_HOME/svc.sh" start
echo "registered ${RUNNER_NAME} to ${REPO_ARG} with labels ${LABELS}"
