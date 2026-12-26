import csv
import os
import sys
from pathlib import Path

from docore_ai.config.db import get_connection, init_db

init_db()


def read_config_file(path):
    settings = {}
    if not path.is_file():
        return settings
    with path.open("r", newline="", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            category = (row.get("category") or "").strip()
            key = (row.get("config_key") or "").strip()
            value = (row.get("config_value") or "").strip()
            if not category or not key or not value:
                raise ValueError(f"Invalid row in {path}: {row}")
            settings[(category, key)] = value
    return settings


def main():
    config_dir = Path(os.environ.get("DOCOREAI_CONFIG_DIR", "/app/configs"))
    client = os.environ.get("DOCOREAI_CLIENT_ID", "").strip()
    env = os.environ.get("DOCOREAI_ENV", "").strip()

    if bool(client) != bool(env):
        print("ERROR: set both DOCOREAI_CLIENT_ID and DOCOREAI_ENV, not just one", file=sys.stderr)
        return 1

    if not client and not env:
        # Backward compatibility: legacy DOCOREAI_CLIENT_ENV_ID={client}_{env}
        legacy = os.environ.get("DOCOREAI_CLIENT_ENV_ID", "").strip()
        parts = legacy.split("_", 1)
        if len(parts) != 2 or not all(parts):
            print("ERROR: set DOCOREAI_CLIENT_ID and DOCOREAI_ENV "
                  "(or legacy DOCOREAI_CLIENT_ENV_ID={client}_{env})", file=sys.stderr)
            return 1
        client, env = parts    

    defaults_path = config_dir / "defaults.csv"
    client_path = config_dir / "clients" / client / f"{client}-{env}.csv"

    settings = read_config_file(defaults_path)
    client_settings = read_config_file(client_path)

    if not client_settings:
        print(f"WARNING: No client config found at {client_path}, using defaults only")

    settings.update(client_settings)

    if not settings:
        print("No configuration to apply.")
        return 0

    conn = get_connection()
    cur = conn.cursor()

    # Apply phase2 settings
    TABLE = "wp_docoreai_phase2_config"
    for (category, key), value in settings.items():
        if category == "governance":
            continue  # handled separately below
        cur.execute(
            f"UPDATE {TABLE} SET config_value = ? WHERE category = ? AND config_key = ?",
            (value, category, key),
        )
        if cur.rowcount == 0:
            _v = value.strip()
            if _v.lower() in ("true", "false"):
                vtype = "bool"
            elif _v.lstrip("-").isdigit():
                vtype = "int"
            elif _v.lstrip("-").replace(".", "", 1).isdigit():
                vtype = "float"
            else:
                vtype = "string"
            cur.execute(
                f"INSERT INTO {TABLE} (category, config_key, config_value, default_value, value_type) VALUES (?, ?, ?, ?, ?)",
                (category, key, value, value, vtype),
            )

    # Apply governance settings
    gov = {key: val for (cat, key), val in settings.items() if cat == "governance"}
    if gov:
        cur.execute("""
            UPDATE governance_settings SET
                enable_governance   = ?,
                enable_block_risky  = ?,
                confidence_threshold = ?,
                updated_at          = datetime('now')
            WHERE id = 1
        """, (
            int(gov.get("enable_governance", 1)),
            int(gov.get("enable_block_risky", 1)),
            int(gov.get("confidence_threshold", 70)),
        ))
        print(f"Governance settings applied: {gov}")

    conn.commit()
    conn.close()
    print(f"Config applied: {len(settings)} settings for client={client} env={env}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
