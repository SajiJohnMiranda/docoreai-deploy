ARG BASE_TAG=v1
FROM ghcr.io/sajijohnmiranda/docoreai-deploy-base:${BASE_TAG}

ARG DOCOREAI_VERSION=2.8.6

RUN pip install --no-cache-dir --no-deps docoreai==${DOCOREAI_VERSION} && pip check
    
ENV DOCOREAI_ENV_PATH=/app/data
ENV DOCOREAI_CONFIG_DIR=/app/configs

# Deployment profile: federal (default) or org. Edit this default per client repo.
# Baked into a file at build time (not an ENV), so it can't be overridden at runtime.
ARG DOCOREAI_DEPLOYMENT_PROFILE=federal
RUN set -eu; \
    case "$DOCOREAI_DEPLOYMENT_PROFILE" in \
      org|federal) \
        mkdir -p /etc/docoreai && \
        printf '%s\n' "$DOCOREAI_DEPLOYMENT_PROFILE" > /etc/docoreai/deployment-profile ;; \
      *) \
        echo "ERROR: invalid DOCOREAI_DEPLOYMENT_PROFILE='$DOCOREAI_DEPLOYMENT_PROFILE' (expected org or federal)"; \
        exit 1 ;; \
    esac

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
