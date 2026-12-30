# docoreai-deploy

Template repo for packaging **DoCoreAI** into a per-client image. A client's AI
app is built **on top of** this image, so DoCoreAI runs in the same container and
the same Python process as the app — with no application code changes.

This repo is the **template**. Each client gets their own copy named
`docoreai-deploy-<client>` (e.g. `docoreai-deploy-acme`), carrying only that
client's config.

## Image layers

Three images, built in order:

| Image | Built by | Rebuilt | Contents |
|---|---|---|---|
| `docoreai-deploy-base` | DoCoreAI | Rarely | Python, all dependencies, the baked embedding model |
| `docoreai-deploy-<client>` | DoCoreAI (this repo) | Per release | Base + pinned DoCoreAI SDK, `apply_config.py`, `configs/`, Litestream, `docoreai-start`, `docoreai-run` |
| client app image | Client | Their releases | `FROM docoreai-deploy-<client>` + their app, started with `docoreai-run` |

## What this image provides

Baked in and ready to use:
- `docoreai-run` and `docoreai-start` on `PATH` (`/usr/local/bin`)
- the pinned DoCoreAI SDK (installed, so the `.pth` patch is active for any Python in the image)
- `apply_config.py` and the `configs/` folder
- Litestream + `/etc/litestream.yml` (optional at runtime)
- presets: `DOCOREAI_ENV_PATH=/app/data`, `DOCOREAI_CONFIG_DIR=/app/configs`

## Startup contract

The app image starts DoCoreAI by running `docoreai-run <app start command>`.
There is **no `entrypoint.sh` in the app repo any more** — `docoreai-run` (baked
into this image) handles it.

`docoreai-run` calls `docoreai-start`, which on every container start:
1. Checks `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV`, and that the client's CSV exists.
2. Restores the DB from Azure Blob if Litestream is configured.
3. `docoreai init`
4. `python /app/apply_config.py`
5. `docoreai clear_cache`
6. Starts DoCoreAI (`docoreai-fed start`) and waits for `docoreai_autopatch.pth` (up to 60s).

When DoCoreAI is ready, `docoreai-run` starts the app (wrapped in
`litestream replicate` when Litestream is configured). If DoCoreAI is not ready
within 60s, the container fails loudly instead of starting the app ungoverned.

## Using it in the app repo

In the client's app `Dockerfile`, build `FROM` the deploy image and put
`docoreai-run` in front of the start command:

```dockerfile
ARG DEPLOY_VERSION=<version>
FROM ghcr.io/<owner>/docoreai-deploy-<client>:${DEPLOY_VERSION}

COPY . /app

CMD ["docoreai-run", "python", "/app/your_app.py"]
```

Alternative: set `ENTRYPOINT ["docoreai-run"]` and keep the app's own `CMD` as
the start command. Either way: exactly one base image, and one `CMD`.

## Environment variables

Set on the container (not in the Dockerfile):

| Variable | Required | Meaning |
|---|---|---|
| `DOCOREAI_CLIENT_ID` | Yes | Client folder name, e.g. `acme` |
| `DOCOREAI_ENV` | Yes | Environment, e.g. `prod` |
| `DOCOREAI_CLIENT_ENV_ID` | Legacy | `acme_prod` fallback if the two above are unset |
| `DOCOREAI_ENV_PATH` | Preset | `/app/data` — set by the image, do not change |
| `LITESTREAM_AZURE_ACCOUNT_NAME` | Optional | Enables DB restore/backup to Azure Blob |
| `LITESTREAM_AZURE_ACCOUNT_KEY` | Optional | Azure Blob key (secret) |
| `LITESTREAM_AZURE_CONTAINER` | Optional | Azure Blob container |

Secrets (LLM provider keys, DoCoreAI token) are passed as env vars from a secret
store. Never put secrets in a CSV or the image.

## Config files

- `configs/defaults.csv` — settings every client inherits.
- `configs/clients/<client>/<client>-<env>.csv` — that client's overrides.

Rules:
- Columns: `category,config_key,config_value` plus an optional `comments`.
- Every row needs a non-empty value. Do not use `#` comment lines.
- Values in the client file override `defaults.csv`.
- The CSV is the only source of production config. No secrets in a CSV.

## Onboard a new client

1. **Create the client repo** from this template, named `docoreai-deploy-<client>`.
2. **Initialize** — run the **Initialize client** workflow (Actions -> Initialize
   client) with `client` and `env`. It creates
   `configs/clients/<client>/<client>-<env>.csv` from the sample and removes the
   sample. (Or copy it manually.)
3. **Edit the client CSV** with that client's settings.
4. **Build & publish** — run the **Build deploy image** workflow with a `version`
   (e.g. `1.0.0`). It publishes `ghcr.io/<owner>/docoreai-deploy-<client>:<version>`
   plus a commit-SHA tag. (A push to `main` also builds the commit tag.)
5. **Hand over to the client**: the image name, the `<version>`, their
   `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV`, and pull access.

> The **Build deploy image** and **Initialize client** workflows run only in a
> client repo made from this template, not in the template repo itself.

## Base image (rarely)

The base image is built and published by DoCoreAI; clients never build it. To
publish a new one, run the **Build base image** workflow with a tag (e.g. `v1`).
The deploy image's `FROM` uses that tag via `BASE_TAG` (default `v1`).
