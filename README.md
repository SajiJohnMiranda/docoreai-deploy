# DoCoreAI — Container Deployment

DoCoreAI governs your LLM spend from **inside** your own application's
container. You build your app image on top of the DoCoreAI image, so DoCoreAI
runs in the same container as your app and measures every LLM call
automatically. **No application code changes. Prompts never leave your
environment.**

## Overview

- **One container.** Your app and DoCoreAI run together, built from the DoCoreAI
  image. DoCoreAI is not a proxy or gateway — your app still calls the LLM
  provider directly.
- **Privacy-first.** Only cost and token metadata is recorded. Prompt and
  response content never leaves your environment.
- **Fails open.** If DoCoreAI ever can't start, your app keeps serving requests —
  you simply lose cost governance until it's back.
- **No code changes.** DoCoreAI attaches to your LLM calls automatically at
  startup.

## How it works

A single command, `docoreai-run`, starts DoCoreAI first, waits until it is
ready, and only then starts your app:

```
container start  ->  docoreai-run  ->  DoCoreAI ready  ->  your app runs
```

## What DoCoreAI provides to you

DoCoreAI builds and maintains your image — you don't build it. Before you deploy,
you receive:

- Your **image name and version** (e.g. `ghcr.io/.../docoreai-deploy-<you>:<version>`)
- Your **`DOCOREAI_CLIENT_ID`** and **`DOCOREAI_ENV`** values
- **Access to pull** the image

## At a glance
 
- **One container.** Your app and DoCoreAI run together. DoCoreAI is not a proxy
  or gateway — your app still calls the LLM provider directly.
- **Privacy-first.** Only cost and token metadata is recorded. Prompt and
  response content never leaves your environment.
- **Fails open.** If DoCoreAI can't start, your app keeps serving requests — you
  lose only cost governance until it's back.
- **No code changes.** DoCoreAI attaches to your LLM calls automatically at
  startup.
 
## How the images fit together
 
DoCoreAI is delivered as a container image that your application builds on.
Three layers:
 
| Layer | Maintained by | Changes | Contents |
|---|---|---|---|
| Base image | DoCoreAI | Rarely | Python, all dependencies, the bundled models |
| Your DoCoreAI image | DoCoreAI | Per release | Base + pinned DoCoreAI SDK, your configuration, Litestream, and the `docoreai-start` / `docoreai-run` commands |
| Your app image | You | Your releases | Built `FROM` your DoCoreAI image + your application, started with `docoreai-run` |
 
You receive a **versioned** image (e.g. `:1.0.0`) from DoCoreAI — you don't build
the DoCoreAI layers.
 
## What's inside your DoCoreAI image
 
Baked in and ready to use:
- the `docoreai-run` and `docoreai-start` commands (on `PATH`)
- the pinned DoCoreAI SDK, so governance attaches to any Python process in the container
- your configuration
- Litestream, for optional database backup
- preset paths: `DOCOREAI_ENV_PATH=/app/data`, `DOCOREAI_CONFIG_DIR=/app/configs`
 
## Startup sequence
 
Your app starts DoCoreAI with one command: `docoreai-run <your start command>`.
There is no entrypoint script for you to write — `docoreai-run` handles it.
 
On every container start, `docoreai-run` runs `docoreai-start`, which:
1. Checks `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV`, and that your configuration is present.
2. Restores the local database from backup if Litestream is configured.
3. Initializes DoCoreAI.
4. Applies your configuration.
5. Clears any stale cache.
6. Starts the governance engine and waits until it is ready (up to 60 seconds).
 
When DoCoreAI is ready, `docoreai-run` starts your app (wrapped in continuous
backup when Litestream is configured). If DoCoreAI is not ready within 60
seconds, the container stops with an error instead of running your app
ungoverned.
 
## Integrate into your app
 
In your application's `Dockerfile`, **replace** your existing `FROM` line with
your DoCoreAI image, and put `docoreai-run` in front of your start command.
Nothing else in your Dockerfile changes.
 
```dockerfile
ARG DEPLOY_VERSION=<version>
FROM ghcr.io/<your-docoreai-image>:${DEPLOY_VERSION}
 
# your application files, unchanged
COPY . /app
 
# docoreai-run starts DoCoreAI first (waits until ready), then your app
CMD ["docoreai-run", "python", "/app/your_app.py"]
```
 
**Alternative:** set `ENTRYPOINT ["docoreai-run"]` and keep your own `CMD` as
your start command — `docoreai-run` then wraps it automatically, and you don't
change your `CMD` at all.
 
Two rules:
- **One `FROM`.** A Dockerfile builds on one base image. Replace your existing
  `FROM`; don't add a second.
- **One `CMD`.** Docker runs only the last `CMD`. Keep a single `CMD` with
  `docoreai-run` in front.
 
## Environment variables
 
Set these on the container in your platform (Azure Container Apps, ECS,
Kubernetes, etc.) — not in the Dockerfile.
 
**Required:**
 
| Variable | Meaning |
|---|---|
| `DOCOREAI_CLIENT_ID` | Your client id, e.g. `acme` |
| `DOCOREAI_ENV` | Environment to run, e.g. `prod` |
 
> Legacy fallback: `DOCOREAI_CLIENT_ENV_ID=acme_prod` still works if the two
> above are unset. Prefer the two separate variables.
 
**Preset by the image (do not change):**
 
| Variable | Value | Purpose |
|---|---|---|
| `DOCOREAI_ENV_PATH` | `/app/data` | Where DoCoreAI stores its local database |
| `DOCOREAI_CONFIG_DIR` | `/app/configs` | Where your baked-in configuration lives |
 
**Optional — database backup to Azure Blob:**
 
| Variable | Meaning |
|---|---|
| `LITESTREAM_AZURE_ACCOUNT_NAME` | Storage account name (enables backup and restore) |
| `LITESTREAM_AZURE_ACCOUNT_KEY` | Storage account key — store as a secret |
| `LITESTREAM_AZURE_CONTAINER` | Blob container name |
 
**Secrets** — your LLM provider API keys and your DoCoreAI token — are passed as
environment variables from your platform's secret store, using the names
DoCoreAI provides. **Never** put secrets in the image, the Dockerfile, or a
configuration file.
 
## Configuration
 
Your settings are baked into your image by DoCoreAI and applied automatically
every time the container starts — there are no configuration files for you to
manage in production. Configuration layers your client-specific settings over
shared defaults, so your image only differs where it needs to. To change a
setting, contact DoCoreAI; a new image version is published with the change, and
you redeploy with that version.
 
## Deploy and verify
 
1. Build your app image from the edited `Dockerfile`.
2. Deploy it with the required environment variables set.
3. Check the container logs — you should see DoCoreAI report ready **before** your
   app starts:
 
```
Starting DoCoreAI for client=acme env=prod
Waiting for DoCoreAI to initialize...
DoCoreAI ready.
# ...then your app's normal startup line
```
 
If `DoCoreAI ready.` appears, followed by your app starting, the deployment is
healthy and every LLM call is now governed.
 
## Troubleshooting
 
| Symptom | What to check |
|---|---|
| Container won't start | `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV` are set and match the values DoCoreAI gave you |
| No `DoCoreAI ready.` within 60s | The container fails on purpose. Capture the logs and contact DoCoreAI support |
| App runs but no cost data | Your start command is `docoreai-run ...` (not the app directly), and your image is built `FROM` your DoCoreAI image |
| Need to roll back | Redeploy your previous image tag. DoCoreAI fails open, so your app keeps serving even if DoCoreAI can't start |
 
## Privacy
 
DoCoreAI extracts only metadata, locally. Prompt and response content is never
stored or sent.
 
| Data | Stored locally | Sent to DoCoreAI cloud |
|---|---|---|
| Prompt content | Never | Never |
| Response content | Never | Never |
| Token counts | Yes | Aggregated |
| Cost per request | Yes | Aggregated |
| Latency | Yes | Aggregated |
| Model name | Yes | Aggregated |
 
## Support
 
Questions or help with deployment: contact your DoCoreAI representative.
