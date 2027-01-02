#!/bin/sh
# docoreai-run — owned by DoCoreAI. Baked into the image.
# Runs DoCoreAI first (blocks until ready), then starts the client app.
set -e

docoreai-start

_ls_set=0
[ -n "$LITESTREAM_AZURE_ACCOUNT_NAME" ] && _ls_set=$((_ls_set+1))
[ -n "$LITESTREAM_AZURE_ACCOUNT_KEY" ]  && _ls_set=$((_ls_set+1))
[ -n "$LITESTREAM_AZURE_CONTAINER" ]    && _ls_set=$((_ls_set+1))
if [ "$_ls_set" -gt 0 ] && [ "$_ls_set" -lt 3 ]; then
    echo "ERROR: Litestream needs all of LITESTREAM_AZURE_ACCOUNT_NAME, _ACCOUNT_KEY, _CONTAINER (or none)"
    exit 1
fi
if [ "$_ls_set" -eq 3 ]; then
    echo "DB replication to Azure Blob is active."
    exec litestream replicate -config /etc/litestream.yml -exec "$*"
else
    exec "$@"
fi
