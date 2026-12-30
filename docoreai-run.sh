#!/bin/sh
# docoreai-run — owned by DoCoreAI. Baked into the image.
# Runs DoCoreAI first (blocks until ready), then starts the client app.
set -e

docoreai-start

if [ -n "$LITESTREAM_AZURE_ACCOUNT_NAME" ]; then
    echo "DB replication to Azure Blob is active."
    exec litestream replicate -config /etc/litestream.yml -exec "$*"
else
    exec "$@"
fi
