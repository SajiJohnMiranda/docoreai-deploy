ARG BASE_TAG=v1
FROM ghcr.io/sajijohnmiranda/docoreai-deploy-base:${BASE_TAG}

ARG DOCOREAI_VERSION=2.8.6

RUN pip install --no-cache-dir --no-deps docoreai==${DOCOREAI_VERSION} && pip check
    
ENV DOCOREAI_ENV_PATH=/app/data
ENV DOCOREAI_CONFIG_DIR=/app/configs

WORKDIR /app
ARG DOCOREAI_CONFIG_REF=unknown
ENV DOCOREAI_CONFIG_REF=${DOCOREAI_CONFIG_REF}

#COPY entrypoint.sh /entrypoint.sh
COPY apply_config.py /app/apply_config.py
COPY configs/ /app/configs/

RUN mkdir -p /app/data
#ENTRYPOINT ["/entrypoint.sh"]
