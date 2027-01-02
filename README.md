<p align="center">
  <img src="https://docoreai.com/wp-content/uploads/2026/06/docoreai_logo-2026_.png" alt="DoCoreAI Logo" width="75">
</p>

<h1 align="center">DoCoreAI — Container Deployment</h1>

<p align="center">
  <strong>Autonomous AI Cost Governance — without logging a single prompt.</strong>
</p>

<p align="center">
  <a href="https://pypi.org/project/docoreai/"><img src="https://img.shields.io/pypi/v/docoreai?color=blue&label=PyPI" alt="PyPI"></a>
  <a href="https://pypi.org/project/docoreai/"><img src="https://img.shields.io/pypi/pyversions/docoreai?label=Python" alt="Python"></a>
  <a href="https://docoreai.com/docs"><img src="https://img.shields.io/badge/Docs-docoreai.com-green" alt="Docs"></a>
  <a href="https://docoreai.com"><img src="https://img.shields.io/badge/Website-docoreai.com-orange" alt="Website"></a>
</p>

---

DoCoreAI is a privacy-first SDK that predicts and controls LLM API spend in real time. It runs inside your own application's container, in the same Python environment as your app, and measures every LLM call automatically. **No proxy. No gateway. No application code changes. Prompts never leave your environment.**

DoCoreAI governs your LLM spend from **inside** your own application's container. Your app image is built on top of the DoCoreAI image, so DoCoreAI runs in the same container — and the same Python process — as your app, and measures every LLM call automatically. **No application code changes. Prompts never leave your environment.**

Your app image is built on top of the DoCoreAI image.

<p align="center">
  <a href="https://docoreai.com">Website</a> · <a href="https://docoreai.com/docs">Docs</a> · <a href="https://pypi.org/project/docoreai/">PyPI</a>
</p>

This guide covers how deployment works, how to integrate DoCoreAI into your app, the environment variables to set, and how to deploy, verify, and troubleshoot.

---

## Table of Contents

- [At a Glance](#at-a-glance)
- [How It Works](#how-it-works)
- [How the Images Fit Together](#how-the-images-fit-together)
- [What DoCoreAI Provides to You](#what-docoreai-provides-to-you)
- [What's Inside Your DoCoreAI Image](#whats-inside-your-docoreai-image)
- [Startup Sequence](#startup-sequence)
- [Integrate into Your App](#integrate-into-your-app)
- [Environment Variables](#environment-variables)
- [Configuration](#configuration)
- [Deploy and Verify](#deploy-and-verify)
- [Troubleshooting](#troubleshooting)
- [Privacy](#privacy)
- [Support](#support)

---

## At a Glance

- **One container.** Your app and DoCoreAI run together. DoCoreAI is not a proxy or gateway — your app still calls the LLM provider directly.
- **Privacy-first.** Only cost and token metadata is recorded. Prompt and response content never leaves your environment.
- **Fails open while running.** If DoCoreAI has an error while your app is running, your LLM calls still go through.
- **Stops at startup if not ready.** If DoCoreAI is not ready in 60 seconds, the container stops, so your app never runs without governance by mistake.
- **No code changes.** DoCoreAI attaches to your LLM calls automatically at startup.

---

## How It Works

A single command, `docoreai-run`, starts DoCoreAI first, waits until it is ready, and only then starts your app:

```
container start  ->  docoreai-run  ->  DoCoreAI ready  ->  your app runs
```

---

## How the Images Fit Together

DoCoreAI is delivered as a container image that your application builds on. Three layers:

| Layer                  | Maintained by | Changes      | Contents                                                                                                                              |
| :--------------------- | :------------ | :----------- | :------------------------------------------------------------------------------------------------------------------------------------ |
| Base image             | DoCoreAI      | Rarely       | Python, all dependencies, the bundled models                                                                                          |
| Your DoCoreAI image    | DoCoreAI      | Per release  | Base + pinned DoCoreAI SDK, your configuration, Litestream, and the `docoreai-start` / `docoreai-run` commands                        |
| Your app image         | You           | Your releases| Built `FROM` your DoCoreAI image + your application, started with `docoreai-run`                                                      |

You receive a **versioned** image (e.g. `:1.0.0`) from DoCoreAI — you don't build the DoCoreAI layers.

---

## What DoCoreAI Provides to You

DoCoreAI builds and maintains your image. Before you deploy, you receive:

- Your **image name and tag** (e.g. `ghcr.io/.../docoreai-deploy-<partner>:<customer>-<env>-<version>`)
- **Access to pull** the image

Your customer id, environment and deployment profile are already baked into the image — you do not set them.

---

## What's Inside Your DoCoreAI Image

Baked in and ready to use:

- the `docoreai-run` and `docoreai-start` commands (on `PATH`)
- the pinned DoCoreAI SDK, so governance attaches to any Python process in the container
- your configuration
- Litestream, for optional database backup
- preset paths: `DOCOREAI_ENV_PATH=/app/data`, `DOCOREAI_CONFIG_DIR=/app/configs`

---

## Startup Sequence

Your app starts DoCoreAI with one command: `docoreai-run <your start command>`. There is no entrypoint script for you to write — `docoreai-run` handles it.

On every container start, `docoreai-run` runs `docoreai-start`, which:

1. Checks `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV`, and that your configuration is present.
2. Restores the local database from backup if Litestream is configured.
3. Initializes DoCoreAI.
4. Applies your configuration.
5. Clears any stale cache.
6. Starts the governance engine and waits until it is ready (up to 60 seconds).

When DoCoreAI is ready, `docoreai-run` starts your app (wrapped in continuous backup when Litestream is configured). If DoCoreAI is not ready within 60 seconds, the container stops with an error instead of running your app ungoverned.

---

## Integrate into Your App

In your application's `Dockerfile`, **replace** your existing `FROM` line with your DoCoreAI image, and put `docoreai-run` in front of your start command. Nothing else in your Dockerfile changes, as long as your app works on Python 3.12 or later. DoCoreAI requires Python >= 3.12, and your app runs on the Python in the DoCoreAI image. Your own `pip install` steps still run on top of it.

```dockerfile
ARG DEPLOY_VERSION=<customer>-<env>-<version>
FROM ghcr.io/<your-docoreai-image>:${DEPLOY_VERSION}

# your application files, unchanged
COPY . /app

# docoreai-run starts DoCoreAI first (waits until ready), then your app
CMD ["docoreai-run", "python", "/app/your_app.py"]
```

**Alternative:** set `ENTRYPOINT ["docoreai-run"]` and keep your own `CMD` as your start command — `docoreai-run` then wraps it automatically, and you don't change your `CMD` at all.

Two rules:

- **One `FROM`.** A Dockerfile builds on one base image. Replace your existing `FROM`; don't add a second.
- **One `CMD`.** Docker runs only the last `CMD`. Keep a single `CMD` with `docoreai-run` in front.

---

## Environment Variables

Set these on the container in your platform (Azure Container Apps, ECS, Kubernetes, etc.) — not in the Dockerfile.

### Required

| Variable              | Meaning                            |
| :-------------------- | :--------------------------------- |
| `DOCOREAI_CLIENT_ID`  | Your client id, e.g. `acme`        |
| `DOCOREAI_ENV`        | Environment to run, e.g. `prod`    |

> **Legacy fallback:** `DOCOREAI_CLIENT_ENV_ID=acme_prod` still works if the two above are unset. Prefer the two separate variables.

### Preset by the Image (do not change)

| Variable              | Value          | Purpose                                       |
| :-------------------- | :------------- | :--------------------------------------------- |
| `DOCOREAI_ENV_PATH`   | `/app/data`    | Where DoCoreAI stores its local database       |
| `DOCOREAI_CONFIG_DIR` | `/app/configs` | Where your baked-in configuration lives        |

### Optional — Database Backup to Azure Blob

| Variable                          | Meaning                                              |
| :-------------------------------- | :--------------------------------------------------- |
| `LITESTREAM_AZURE_ACCOUNT_NAME`   | Storage account name (enables backup and restore)    |
| `LITESTREAM_AZURE_ACCOUNT_KEY`    | Storage account key — store as a secret              |
| `LITESTREAM_AZURE_CONTAINER`      | Blob container name                                  |

### Secrets

**Secrets** — your LLM provider API keys and your DoCoreAI token — are passed as environment variables from your platform's secret store, using the names DoCoreAI provides. **Never** put secrets in the image, the Dockerfile, or a configuration file.

---

## Configuration

Your settings are baked into your image by DoCoreAI and applied automatically every time the container starts — there are no configuration files for you to manage in production. Configuration layers your client-specific settings over shared defaults, so your image only differs where it needs to. To change a setting, contact DoCoreAI; a new image version is published with the change, and you redeploy with that version.

---

## Deploy and Verify

1. Build your app image from the edited `Dockerfile`.
2. Deploy it with the required environment variables set.
3. Check the container logs — you should see DoCoreAI report ready **before** your app starts:

```
Starting DoCoreAI for client=acme env=prod
Waiting for DoCoreAI to initialize...
DoCoreAI ready.
# ...then your app's normal startup line
```

If `DoCoreAI ready.` appears, followed by your app starting, the deployment is healthy and every LLM call is now governed.

---

## Troubleshooting

| Symptom                             | What to check                                                                                                                 |
| :---------------------------------- | :---------------------------------------------------------------------------------------------------------------------------- |
| Container won't start               | `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV` are set and match the values DoCoreAI gave you                                       |
| No `DoCoreAI ready.` within 60s     | The container fails on purpose. Capture the logs and contact DoCoreAI support                                                 |
| App runs but no cost data           | Your start command is `docoreai-run ...` (not the app directly), and your image is built `FROM` your DoCoreAI image           |
| Need to roll back                   | Redeploy your previous image tag                                                                                              |

---

## Privacy

DoCoreAI extracts only metadata, locally. Prompt and response content is never stored or sent.

| Data                                                    | Stored locally | Sent anywhere                              |
| :------------------------------------------------------ | :------------- | :----------------------------------------- |
| Prompt content                                          | Never          | Never                                      |
| Response content                                        | Never          | Never                                      |
| Token counts, cost per request, latency, model name     | Yes            | Depends on your configuration (see below)  |

Where the metadata goes depends on your configuration:

| Configuration        | Where the metadata goes                        |
| :------------------- | :--------------------------------------------- |
| Azure Log Analytics  | Your own Azure Log Analytics workspace         |
| DoCoreAI cloud       | Aggregated metadata goes to DoCoreAI cloud     |

Your configuration is set in your DoCoreAI image. Ask DoCoreAI which one applies to you.

---

## Support

Questions or help with deployment: contact **info@docoreai.com**

---

<p align="center">
  <sub>Built with privacy in mind. &copy; DoCoreAI</sub>
</p>
