# docoreai-deploy

Template for running DoCoreAI inside a client's AI app container.
Start a client from this template, then add that client's config.

## Layout
- `Dockerfile.base` + `requirements.txt`: dependencies image (rebuilt rarely).
- `Dockerfile`: adds the pinned DoCoreAI SDK, `apply_config.py` and `configs/`.
- `apply_config.py`: writes the CSV config into DoCoreAI's DB on every container start.
- `configs/defaults.csv`: settings every client inherits.
- `configs/clients/<client>/<client>-<env>.csv`: that client's overrides.

## Env vars (set on the container)
- `DOCOREAI_CLIENT_ID`: client folder name, e.g. `acme`
- `DOCOREAI_ENV`: environment, e.g. `prod`
- (legacy) `DOCOREAI_CLIENT_ENV_ID=acme_prod` still works as a fallback.

## Config file rules
- Columns: `category,config_key,config_value` plus an optional `comments`.
- Every row needs a non-empty value. Do not use `#` comment lines.
- Values in the client file override `defaults.csv`.
- The CSV is the only source of production config.
- Never put API keys, passwords or other secrets in a CSV. Use container env vars or a secret store.

## Startup contract
This image sets no ENTRYPOINT, so config is NOT applied automatically. The app repo's
entrypoint must do this, in order, on every container start:
1. Check `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV`, and that the client's CSV exists.
2. Restore the DB from backup if one is configured (Litestream).
3. `docoreai init`
4. `python /app/apply_config.py`
5. `docoreai clear_cache`
6. Start DoCoreAI (`docoreai-fed start`) and wait for `docoreai_autopatch.pth` in site-packages.
7. Start the client app.
A working example is `entrypoint.sh` in `pwc-groq-ai-app`.

## Onboard a new client
1. Create `configs/clients/<client>/<client>-<env>.csv` (copy `clients/sample`).
2. Keep only that client's files in their copy of this repo.
3. The base image is built and published by DoCoreAI. Clients do not build it. To publish a new one: `docker build -f Dockerfile.base -t ghcr.io/<owner>/docoreai-deploy-base:<tag> .` then push it.
4. Build the deploy image: `docker build --build-arg DOCOREAI_CONFIG_REF=$(git rev-parse --short HEAD) -t ghcr.io/<owner>/docoreai-deploy-<client>:<version> .`
5. The client's app image is built FROM that pinned version, not `:main`.
6. Set `DOCOREAI_CLIENT_ID` and `DOCOREAI_ENV` on the container.
