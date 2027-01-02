#!/bin/sh
# docoreai-start — owned by DoCoreAI. Baked into the image. Clients never edit this.
# Prepares DoCoreAI and returns when ready. Does NOT start the client app.
set -e

# Customer identity is baked into the image as files — authoritative, and not
# overridable by runtime environment variables.
if [ -r /etc/docoreai/client-id ] && [ -r /etc/docoreai/environment ]; then
    DOCOREAI_CLIENT_ID=$(tr -d '[:space:]' < /etc/docoreai/client-id)
    DOCOREAI_ENV=$(tr -d '[:space:]' < /etc/docoreai/environment)
elif [ -z "$DOCOREAI_CLIENT_ID" ] && [ -z "$DOCOREAI_ENV" ] && [ -n "$DOCOREAI_CLIENT_ENV_ID" ]; then
    # Legacy fallback for older images
    DOCOREAI_CLIENT_ID=$(echo "$DOCOREAI_CLIENT_ENV_ID" | cut -d_ -f1)
    DOCOREAI_ENV=$(echo "$DOCOREAI_CLIENT_ENV_ID" | cut -d_ -f2-)
fi
if [ -z "$DOCOREAI_CLIENT_ID" ] || [ -z "$DOCOREAI_ENV" ]; then
    echo "ERROR: customer identity missing (no /etc/docoreai/client-id, and DOCOREAI_CLIENT_ID unset)"
    exit 1
fi
export DOCOREAI_CLIENT_ID DOCOREAI_ENV

CONFIG_FILE="/app/configs/clients/$DOCOREAI_CLIENT_ID/$DOCOREAI_CLIENT_ID-$DOCOREAI_ENV.csv"
if [ ! -f "$CONFIG_FILE" ]; then
    echo "ERROR: Client config not found: $CONFIG_FILE"
    exit 1
fi

mkdir -p /app/data

# Restore DB from Azure Blob if Litestream is configured
# Require all three Azure backup vars together, or none
_ls_set=0
[ -n "$LITESTREAM_AZURE_ACCOUNT_NAME" ] && _ls_set=$((_ls_set+1))
[ -n "$LITESTREAM_AZURE_ACCOUNT_KEY" ]  && _ls_set=$((_ls_set+1))
[ -n "$LITESTREAM_AZURE_CONTAINER" ]    && _ls_set=$((_ls_set+1))
if [ "$_ls_set" -gt 0 ] && [ "$_ls_set" -lt 3 ]; then
    echo "ERROR: Litestream needs all of LITESTREAM_AZURE_ACCOUNT_NAME, _ACCOUNT_KEY, _CONTAINER (or none)"
    exit 1
fi
if [ "$_ls_set" -eq 3 ]; then
    echo "Checking Azure Blob for existing DB backup..."
    if ! litestream restore -if-db-not-exists -if-replica-exists -config /etc/litestream.yml /app/data/config.db; then
        echo "ERROR: Litestream restore failed — check Azure credentials/connectivity."
        echo "Refusing to start with a possibly-stale database."
        exit 1
    fi
    if [ -f /app/data/config.db ]; then
        echo "DB restored from Azure Blob."
    else
        echo "No existing backup — starting with a fresh DB."
    fi
fi

echo "Starting DoCoreAI for client=$DOCOREAI_CLIENT_ID env=$DOCOREAI_ENV"
docoreai init
python /app/apply_config.py
docoreai clear_cache

# Read the deployment profile (baked into the image from the 'deployment-profile' file)
PROFILE_FILE="/etc/docoreai/deployment-profile"
if [ ! -r "$PROFILE_FILE" ]; then
    echo "ERROR: deployment profile missing ($PROFILE_FILE)"
    exit 1
fi
PROFILE=$(tr -d '[:space:]' < "$PROFILE_FILE")
case "$PROFILE" in
    org)
        echo "Profile: org — starting docoreai"
        command -v docoreai >/dev/null 2>&1 || { echo "ERROR: docoreai command not found"; exit 1; }
        docoreai start &
        ENGINE_PID=$!
        ;;
    federal)
        echo "Profile: federal — starting docoreai-fed"
        command -v docoreai-fed >/dev/null 2>&1 || { echo "ERROR: docoreai-fed command not found"; exit 1; }
        docoreai-fed start &
        ENGINE_PID=$!
        ;;        
    *)
        echo "ERROR: invalid deployment profile: $PROFILE"
        exit 1
        ;;
esac

PTH_FILE=$(python -c "import site; print(site.getsitepackages()[0])")/docoreai_autopatch.pth
echo "Waiting for DoCoreAI to initialize..."
i=0
until [ -s "$PTH_FILE" ] && grep -q "import docore_ai.auto_patch" "$PTH_FILE" 2>/dev/null; do
    if ! kill -0 "$ENGINE_PID" 2>/dev/null; then
        echo "ERROR: DoCoreAI engine (pid $ENGINE_PID) exited during startup"
        exit 1
    fi
    sleep 1
    i=$((i+1))
    if [ $i -ge 60 ]; then
        echo "ERROR: DoCoreAI did not initialize within 60 seconds"
        exit 1
    fi
done
echo "DoCoreAI ready."
sleep 3
