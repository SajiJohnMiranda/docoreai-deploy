#!/bin/sh
# docoreai-start — owned by DoCoreAI. Baked into the image. Clients never edit this.
# Prepares DoCoreAI and returns when ready. Does NOT start the client app.
set -e

# Resolve client + env (legacy fallback kept)
if [ -z "$DOCOREAI_CLIENT_ID" ] && [ -z "$DOCOREAI_ENV" ] && [ -n "$DOCOREAI_CLIENT_ENV_ID" ]; then
    DOCOREAI_CLIENT_ID=$(echo "$DOCOREAI_CLIENT_ENV_ID" | cut -d_ -f1)
    DOCOREAI_ENV=$(echo "$DOCOREAI_CLIENT_ENV_ID" | cut -d_ -f2-)
fi
if [ -z "$DOCOREAI_CLIENT_ID" ] || [ -z "$DOCOREAI_ENV" ]; then
    echo "ERROR: set DOCOREAI_CLIENT_ID and DOCOREAI_ENV. Example: pwc and prod"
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
if [ -n "$LITESTREAM_AZURE_ACCOUNT_NAME" ]; then
    echo "Checking Azure Blob for existing DB backup..."
    litestream restore -if-replica-exists -config /etc/litestream.yml /app/data/config.db \
        && echo "DB restored from Azure Blob" \
        || echo "No backup found — starting with a fresh DB"
fi

echo "Starting DoCoreAI for client=$DOCOREAI_CLIENT_ID env=$DOCOREAI_ENV"
docoreai init
python /app/apply_config.py
docoreai clear_cache

# Start the right engine for this client's profile (federal is the default)
PROFILE="${DOCOREAI_DEPLOYMENT_PROFILE:-federal}"
if [ "$PROFILE" = "org" ]; then
    echo "Profile: org — starting docoreai"
    docoreai start &
else
    echo "Profile: federal — starting docoreai-fed"
    docoreai-fed start &
fi

PTH_FILE=$(python -c "import site; print(site.getsitepackages()[0])")/docoreai_autopatch.pth
echo "Waiting for DoCoreAI to initialize..."
i=0
until [ -f "$PTH_FILE" ]; do
    sleep 1
    i=$((i+1))
    if [ $i -ge 60 ]; then
        echo "ERROR: DoCoreAI did not initialize within 60 seconds"
        exit 1
    fi
done
echo "DoCoreAI ready."
sleep 3
