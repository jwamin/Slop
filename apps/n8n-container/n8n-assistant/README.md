# n8n with the Assistant

A second n8n instance with the n8n Assistant, on Apple `container`. It follows
n8n's
[Docker Compose install guide](https://docs.n8n.io/deploy/host-n8n/install-options/install-using-docker-compose).
`container` has no Compose, so `up.sh` runs the guide's compose file
(`docker/get-n8n-compose.yml` in the n8n repository) as `container` commands.
It starts the services in dependency order and waits on the same health
checks.

## Requirements

The `test` DNS domain must be registered and set as the default. See step 2
of the [top-level README](../README.md#2-register-dns-domains). `up.sh` stops
with instructions if the domain is missing.

## Use

```bash
./up.sh          # start; creates .env with new secrets on the first run
./down.sh        # stop
./down.sh --rm   # stop and delete the containers (volumes are kept)
```

n8n runs on http://127.0.0.1:5680. Set `N8N_PORT` to change the port.

To use the Assistant, give it a model key. Add
`N8N_INSTANCE_AI_MODEL_API_KEY=...` to `.env` and recreate the n8n container,
or set the key in the n8n UI.

## Containers

| Container | Role |
|---|---|
| `sandbox-certs` | Creates mTLS certificates once, then removes itself |
| `sandbox-api` | The sandbox service the Assistant calls |
| `sandbox-runner-1` | Runs sandboxes with Docker-in-Docker |
| `searxng` | Web search for the Assistant |
| `n8n-assistant` | n8n |
| `n8n-assistant-runners` | Runs Code-node code |

Volumes: `n8n-assistant-data` (n8n data) and `n8n-assistant-tls` (mTLS
certificates).

## Differences from the Compose file

- **Fixed names.** The certificates name `sandbox-api` and `sandbox-runner-1`,
  so those container names can't change. Every container gets
  `--dns-search test`, so these bare names resolve.
- **No `--privileged`.** `container` doesn't support it. `sandbox-runner-1`
  gets `--cap-add ALL` instead, and each container is its own VM. This part is
  untested.
- **Image source.** n8n comes from `docker.io`, because `container` refuses
  `docker.n8n.io`'s authentication redirect.
- **Port.** n8n publishes to `127.0.0.1:5680`, because the plain `n8n`
  container already uses 5678.

## Versions

`.env` pins `N8N_VERSION` (n8n and its runners) and `N8N_SANDBOX_VERSION`
(sandbox API, runner and sandbox images, which ship together). Use a stable
`service/v*` release from the sandbox service's releases page, not a staging
one.

`.env` holds secrets. It is in `.gitignore`. Never commit it.
