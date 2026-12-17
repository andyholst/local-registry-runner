# local-registry-runner

Unlimited image registry + CI runner on your own hardware. No quotas, no
account-suspension risk, no per-minute metering. Born from the lesson that
GitHub's free tier (runners, GHCR storage, second accounts) is a fair-use
policy, not a free-compute grant.

## What's here

| Piece | Where | Limits |
|---|---|---|
| OCI registry (`registry:2`) | `docker compose`, container `registry` on `localhost:5000` | your disk |
| Tag pruning | `make prune` (keeps 3 versions + `latest` per repo) | none |
| Disk reclaim | `make gc` (stops registry, garbage-collects) | none |
| GitHub self-hosted runner | `make register-runner REPO=owner/name` | free, unlimited minutes |

## Quick start

```bash
make up                       # start registry
make smoke                    # push alpine, verify catalog
make status                   # container + endpoint health
```

## Tag contract

Push the versioned tag, then `latest`:

```bash
docker build -t localhost:5000/llgenie/vllm:0.9.2 .
docker push localhost:5000/llgenie/vllm:0.9.2
docker tag localhost:5000/llgenie/vllm:0.9.2 localhost:5000/llgenie/vllm:latest
docker push localhost:5000/llgenie/vllm:latest
```

CI pulls digests from `localhost:5000`; consumers on other machines pull
through the LAN/Tailscale address. `docker push` to a plain-http registry
needs the registry in `~/.docker/daemon.json`:

```json
{ "insecure-registries": ["localhost:5000", "LAN-OR-TAILSCALE-IP:5000"] }
```

## Housekeeping

`make prune` deletes everything but the 3 newest version tags and `latest`
per repository; `make gc` reclaims the bytes. Point a weekly cron at both:

```bash
crontab -l | { echo "0 4 * * 1 cd ~/repository/git/local-registry-runner && make prune gc >> /tmp/registry-prune.log 2>&1"; } | crontab -
```

## Registering the runner

Run this **on the machine that should host the runner** — not on the registry
box (the registry stays where your builds happen).

```bash
make register-runner REPO=andyholst/llgenie
```

Installs `~/actions-runner` and registers with labels
`self-hosted,linux,x64,docker,gpu`. With passwordless sudo it also installs a
systemd service; otherwise it prints the manual `runsvc.sh` startup line.
Register once per GitHub repo that should use it (a runner is
per-repo/per-org on the free tier). Re-run with a different `REPO` to move it.

## Workflow-side usage

```yaml
jobs:
  engine-build:
    runs-on: [self-hosted, linux, x64, gpu]
    steps:
      - uses: actions/checkout@v4
      - run: docker build -t localhost:5000/llgenie/$ENGINE:$(git rev-parse --short HEAD) .
      - run: docker push localhost:5000/llgenie/$ENGINE:$(git rev-parse --short HEAD)
```

## Security note

Bind `127.0.0.1` (default) unless you need LAN pulls — then serve over a
Tailscale address instead of an exposed NIC. No auth on plain-http registries;
that's a home-lab tradeoff, document it before anyone else uses it.
