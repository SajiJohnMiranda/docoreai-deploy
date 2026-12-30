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

## Integrate (for developers)

In your application's `Dockerfile`, **replace** your existing `FROM` line with the
DoCoreAI image, and put `docoreai-run` in front of your start command. Nothing
else in your Dockerfile changes.

```dockerfile
ARG DEPLOY_VERSION=<version>
FROM ghcr.io/<your-docoreai-image>:${DEPLOY_VERSION}

# your application files, unchanged
COPY . /app

# docoreai-run starts DoCoreAI first (waits until ready), then your app
CMD ["docoreai-run", "python", "/app/your_app.py"]
```

Two rules:
- **One `FROM`.** A Dockerfile builds on one base image — replace your existing
  `FROM`, don't add a second.
- **One `CMD`.** Keep a single `CMD` with `docoreai-run` in front; Docker runs
  only the last `CMD`.

## Environment variables

Set these on the container in your platform (Azure Container Apps, ECS,
Kubernetes, etc.) — not in the Dockerfile.

| Variable | Required | Meaning |
|---|---|---|
| `DOCOREAI_CLIENT_ID` | Yes | Your client id, e.g. `acme` |
| `DOCOREAI_ENV` | Yes | Environment, e.g. `prod` |
| `LITESTREAM_AZURE_ACCOUNT_NAME` | Optional | Enables DB backup to Azure Blob (restart-safe) |
| `LITESTREAM_AZURE_ACCOUNT_KEY` | Optional | Azure Blob key (store as a secret) |
| `LITESTREAM_AZURE_CONTAINER` | Optional | Azure Blob container name |

Secrets (LLM provider keys, your DoCoreAI token) are passed as environment
variables from your platform's secret store, using the names DoCoreAI provides.
**Never** put secrets in the image or Dockerfile.

## Deploy and verify (for support)

Build the image, deploy it with the variables above set, and check the container
logs. You should see DoCoreAI report ready **before** your app starts:

```
Starting DoCoreAI for client=acme env=prod
Waiting for DoCoreAI to initialize...
DoCoreAI ready.
# ...then your app's normal startup line
```

If you see `DoCoreAI ready.` followed by your app starting, the deployment is
healthy and every LLM call is now governed.

## What happens at startup

When the container starts, `docoreai-run` prepares DoCoreAI, then starts your
app. Preparation (automatic) includes: loading your configuration, restoring the
local database from backup if configured, starting the governance engine, and
waiting until it is ready (up to 60 seconds). If it is not ready in time, the
container stops with an error instead of running your app ungoverned.

## Troubleshooting

- **Container won't start** — confirm `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV` are
  set and match the values DoCoreAI gave you.
- **No `DoCoreAI ready.` in the logs within 60s** — the container fails on
  purpose. Capture the logs and contact DoCoreAI support.
- **App runs but no cost data** — confirm your start command is `docoreai-run ...`
  (not the app directly), and that your image is built `FROM` the DoCoreAI image.
- **Need to roll back** — redeploy your previous image tag. DoCoreAI fails open,
  so your app keeps serving even if DoCoreAI can't start.

## Support

Questions or help with deployment: contact your DoCoreAI representative.
