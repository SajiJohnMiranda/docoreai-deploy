ARG BASE_TAG=v1
FROM ghcr.io/sajijohnmiranda/docoreai-deploy-base:${BASE_TAG}

ARG DOCOREAI_VERSION=2.8.6

RUN pip install --no-cache-dir --no-deps docoreai==${DOCOREAI_VERSION} && pip check
    
ENV DOCOREAI_ENV_PATH=/app/data
ENV DOCOREAI_CONFIG_DIR=/app/configs

# Deployment profile: edit the 'deployment-profile' file (one word: federal or org).
# Baked into the image as a file, so it can't be overridden at runtime.
COPY deployment-profile /etc/docoreai/deployment-profile
RUN p=$(tr -d '[:space:]' < /etc/docoreai/deployment-profile); \
    case "$p" in org|federal) ;; \
      *) echo "ERROR: deployment-profile must be 'org' or 'federal', got '$p'"; exit 1 ;; \
    esac

# Customer identity, baked into files at build time so it can't be overridden at runtime.
ARG DOCOREAI_CLIENT_ID
ARG DOCOREAI_ENV
RUN set -eu; \
    [ -n "${DOCOREAI_CLIENT_ID:-}" ] || { echo "ERROR: DOCOREAI_CLIENT_ID build-arg is required"; exit 1; }; \
    echo "$DOCOREAI_CLIENT_ID" | grep -Eq '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$' \
      || { echo "ERROR: invalid DOCOREAI_CLIENT_ID '${DOCOREAI_CLIENT_ID}'"; exit 1; }; \
    echo "${DOCOREAI_ENV:-}" | grep -Eq '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$' \
      || { echo "ERROR: invalid DOCOREAI_ENV '${DOCOREAI_ENV:-}'"; exit 1; }; \
    mkdir -p /etc/docoreai; \    
    printf '%s\n' "$DOCOREAI_CLIENT_ID" > /etc/docoreai/client-id; \
    printf '%s\n' "$DOCOREAI_ENV" > /etc/docoreai/environment

WORKDIR /app
ARG DOCOREAI_CONFIG_REF=unknown
ENV DOCOREAI_CONFIG_REF=${DOCOREAI_CONFIG_REF}

#COPY entrypoint.sh /entrypoint.sh
# Litestream (SQLite -> Azure Blob). Optional at runtime, controlled by env vars.
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && curl -fsSL https://github.com/benbjohnson/litestream/releases/download/v0.3.13/litestream-v0.3.13-linux-amd64.tar.gz \
       | tar -xz -C /usr/local/bin \
    && rm -rf /var/lib/apt/lists/*

COPY litestream.yml /etc/litestream.yml
COPY docoreai-start.sh /usr/local/bin/docoreai-start
COPY docoreai-run.sh  /usr/local/bin/docoreai-run
RUN chmod +x /usr/local/bin/docoreai-start /usr/local/bin/docoreai-run

COPY apply_config.py /app/apply_config.py
COPY configs/ /app/configs/

RUN mkdir -p /app/data
#ENTRYPOINT ["/entrypoint.sh"]
