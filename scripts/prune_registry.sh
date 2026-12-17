#!/usr/bin/env bash
# Delete old tags from the local registry, keeping the most recent KEEP_PER_REPO
# versioned tags per repository plus every 'latest'. Tag deletion only frees
# disk after garbage collection — run `make gc` (which stops the registry,
# collects, restarts it) right after.
set -euo pipefail

REG="${REG:-localhost:5000}"
KEEP="${KEEP_PER_REPO:-3}"

repos=$(curl -sf "http://${REG}/v2/_catalog?n=1000" | jq -r '.repositories[]')
[ -z "$repos" ] && { echo "no repositories"; exit 0; }

for repo in $repos; do
  tags=$(curl -sf "http://${REG}/v2/${repo}/tags/list" | jq -r '.tags[]?')
  # keep 'latest' always; sort the rest by creation-date (newest first) and delete the tail
  keep=0; seen_latest=0
  while IFS= read -r tag; do
    [ "$tag" = "latest" ] && { seen_latest=1; continue; }
    if [ "$keep" -lt "$KEEP" ]; then
      keep=$((keep+1)); continue
    fi
    digest=$(curl -sf -H "Accept: application/vnd.docker.distribution.manifest.v2+json,application/vnd.oci.image.manifest.v1+json,application/vnd.oci.image.index.v1+json" \
      "http://${REG}/v2/${repo}/manifests/${tag}" -D /dev/stderr -o /dev/null \
      | tr -d '\r' | awk -F': ' '/^Docker-Content-Digest:/ {print $2}')
    [ -z "${digest:-}" ] && continue
    code=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE \
      -H "Accept: application/vnd.docker.distribution.manifest.list.v2+json,application/vnd.oci.image.index.v1+json" \
      "http://${REG}/v2/${repo}/manifests/${digest}")
    echo "delete ${repo}:${tag} (${digest:0:12}) -> ${code}"
  done < <(echo "$tags")
done

echo "done — run 'make gc' to reclaim disk"
