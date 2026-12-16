_ensure_min_just_version := `min="1.51.0"; cur="$(just --version | cut -d' ' -f2)"; if [ "$(printf '%s\n%s\n' "$min" "$cur" | sort -V | head -n1)" != "$min" ]; then echo "just $cur is too old — this justfile requires just >= $min. See https://just.systems/man/en/pre-built-binaries.html" >&2; exit 1; fi`

set dotenv-load := true # Support for .env file

PROJECT_DIR := "dbt_transformations"
# Schema holding the CAM warehouse tables (dbt's `cam` source, var cam_schema).
# `just load` renames the fixture dump's `cam` schema to this.
export ACCESS_MODEL_SCHEMA := env("ACCESS_MODEL_SCHEMA", "dev_include_access")
export DBT_PROJECT_DIR := join(justfile_directory(), "dbt_transformations")
export DBT_PROFILES_DIR := DBT_PROJECT_DIR

# ── Local Postgres ───────────────────────────────────────────────────────────
# One server shared with cam-factory: same container, pinned image and volume,
# so `just pg-up` in either repo creates or starts the same thing. cam-factory
# owns the cam_testdata_* databases; this repo only creates/drops cam_dbt_*.
# Keep these in step with cam-factory's justfile (the digest matters there:
# its committed SQL dumps record the server version).
pg_container := env("CAM_PG_CONTAINER", "cam-testdata-pg")
pg_image := env("CAM_PG_IMAGE", "postgres:18.6@sha256:5a5a84b19854a9ffaa54082c166ff4ec27473a361e496e5ea167f298f2da9722")
pg_port := env("CAM_PG_PORT", "5432")
pg_volume := pg_container + "-data"

# Fixture profile (config/dev.yaml test-profile) dbt points at by default
fixture_profile := env("CAM_FIXTURE_PROFILE", "tiny")

# Export defaults so both Docker and dbt share the same values if .env omits them.
# Without INCLUDEWAREHOUSE_* set, dbt targets the local fixture DB.
export DBT_PG_HOST := env("INCLUDEWAREHOUSE_HOST", "localhost")
export DBT_PG_PORT := env("INCLUDEWAREHOUSE_PORT", pg_port)
export DBT_PG_USER := env("INCLUDEWAREHOUSE_USERNAME", "postgres")
export DBT_PG_PASSWORD := env("INCLUDEWAREHOUSE_PASSWORD", "postgres")
export DBT_PG_DBNAME := env("INCLUDEWAREHOUSE_DATABASE", "cam_dbt_" + fixture_profile)
# Where this project's own models (staging, marts) are built: never the source schema.
export DBT_SCHEMA_NAME := env("INCLUDEWAREHOUSE_SCHEMA_NAME", "dev_include_fhir")

export DB_URI := f'postgresql://{{DBT_PG_USER}}:{{DBT_PG_PASSWORD}}@{{DBT_PG_HOST}}:{{DBT_PG_PORT}}/{{DBT_PG_DBNAME}}'

# Keep in step with config/dev.yaml (model + fixture URLs) and pyproject.toml
cam_version := "0.3.1"
cam_url     := "https://github.com/include-dcc/common-access-model/releases/download/v" + cam_version + "/common_access_model-" + cam_version + "-py3-none-any.whl"

# Basic list of commands and variable names as currently defined
help:
  @echo ----------------------------------
  @echo - Variables Defined
  @echo - CAM Version: {{cam_url}}
  @echo - Postgres: {{pg_container}} on localhost:{{pg_port}}, dbt DB: {{DBT_PG_DBNAME}}
  @echo - Schemas: source {{ACCESS_MODEL_SCHEMA}}, models {{DBT_SCHEMA_NAME}}
  @echo - URI: {{DB_URI}}
  @echo ----------------------------------
  @echo
  @just --list

# Install CAM wheel file, extract the test data into the right places and
# dbt's dependencies
setup: pg-up
  uv sync --upgrade-package "common_access_model @ {{cam_url}}"
  # cd dbt && uv run dbt deps

# Passed to every dbt command that reads the CAM source tables
dbt_vars := "--vars '{cam_schema: " + ACCESS_MODEL_SCHEMA + "}'"

# Install dbt packages (dbt_utils) from packages.yml
[working-directory(PROJECT_DIR)]
dbt-deps:
    uv run dbt deps

# Pull the CAM release's generated dbt sources file into models/cam/
dbt-model:
    uv run scripts/dbtmodel.py --config config/dev.yaml -m cam

# dbt DEBUG
[working-directory(PROJECT_DIR)]
dbt-debug: pg-up
    uv run dbt debug

# dbt run
[working-directory(PROJECT_DIR)]
dbt-run: pg-up
    uv run dbt run {{dbt_vars}}

# Run the generated tests on the CAM source tables (checks the loaded data)
[working-directory(PROJECT_DIR)]
dbt-test-sources: pg-up
    uv run dbt test {{dbt_vars}} --select "source:cam"

# dbt build (models + tests in DAG order), e.g. `just dbt-build --select +fhir_patient`
[working-directory(PROJECT_DIR)]
dbt-build *args="": pg-up
    uv run dbt build {{dbt_vars}} {{args}}

# Lint the dbt models' SQL (sqlfluff with the dbt templater; see .sqlfluff)
lint *paths="dbt_transformations/models":
    uv run sqlfluff lint {{paths}}

# Start the shared Postgres container (trust auth, localhost only); create it if missing
pg-up:
  #!/usr/bin/env bash
  set -euo pipefail
  if [ -z "$(docker ps -aq -f name=^{{pg_container}}$)" ]; then
    docker run -d --name {{pg_container}} \
      -e POSTGRES_HOST_AUTH_METHOD=trust \
      -p 127.0.0.1:{{pg_port}}:5432 \
      -v {{pg_volume}}:/var/lib/postgresql \
      {{pg_image}} >/dev/null
  elif [ -z "$(docker ps -q -f name=^{{pg_container}}$)" ]; then
    docker start {{pg_container}} >/dev/null
  fi
  until docker exec {{pg_container}} pg_isready -h localhost -U postgres -q; do sleep 0.5; done
  echo "ready: postgresql://postgres@localhost:{{pg_port}}/<db>"

# Stop the shared container (cam-factory uses it too); data persists in the volume
pg-down:
  docker stop {{pg_container}}

# psql inside the container, e.g. `just psql cam_dbt_tiny`
psql db=("cam_dbt_" + fixture_profile) *args="":
  docker exec -it {{pg_container}} psql -U postgres -d {{db}} {{args}}

# Download cam-factory test data for a profile into fixtures/<profile>
fixtures profile=fixture_profile:
  uv run scripts/fixtures.py --config config/dev.yaml -p {{profile}}

fixtures-tiny: (fixtures "tiny")

# Fetch a profile's fixtures and load its SQL dump into a fresh cam_dbt_<profile>,
# with the dump's `cam` schema renamed to ACCESS_MODEL_SCHEMA
load profile=fixture_profile: pg-up (fixtures profile)
  #!/usr/bin/env bash
  set -euo pipefail
  db="cam_dbt_{{profile}}"
  # Where the dump sits differs by archive (config/dev.yaml test-profile.<p>.dump)
  rel="$(uv run python -c 'import sys, yaml; print(yaml.safe_load(open("config/dev.yaml"))["test-profile"][sys.argv[1]]["dump"])' {{profile}})"
  dump="fixtures/{{profile}}/$rel"
  if [ ! -f "$dump" ]; then echo "SQL dump not found: $dump" >&2; exit 1; fi
  docker exec {{pg_container}} dropdb -U postgres --if-exists --force "$db"
  docker exec {{pg_container}} createdb -U postgres "$db"
  docker exec -i {{pg_container}} psql -U postgres -d "$db" -q -v ON_ERROR_STOP=1 < "$dump" > /dev/null
  if [ "{{ACCESS_MODEL_SCHEMA}}" != "cam" ]; then
    docker exec {{pg_container}} psql -U postgres -d "$db" -q -v ON_ERROR_STOP=1 \
      -c 'ALTER SCHEMA cam RENAME TO "{{ACCESS_MODEL_SCHEMA}}"'
  fi
  echo "loaded $dump into $db (schema {{ACCESS_MODEL_SCHEMA}})"

create-tiny: (load "tiny")
  docker exec {{pg_container}} psql -U postgres -d cam_dbt_tiny \
    -c 'SELECT * FROM "{{ACCESS_MODEL_SCHEMA}}".concept LIMIT 5'


show-resources:
  #!/usr/bin/env bash
  docker exec {{pg_container}} psql -U postgres -d cam_dbt_tiny \
    -c 'SELECT id, resource_type, access_policy_id FROM "{{DBT_SCHEMA_NAME}}".fhir_resource'

show-resource id:
  #!/usr/bin/env bash
  docker exec -i {{pg_container}} psql -U postgres -d cam_dbt_tiny -t -A \
      -v resource_id="{{id}}" << 'EOF' | jq .
    SELECT jsonb_pretty(resource) FROM "{{DBT_SCHEMA_NAME}}".fhir_resource WHERE id = :'resource_id';
  EOF

[working-directory(PROJECT_DIR)]
run-pipeline: dbt-build
  just show-resources
  just cast-fhir


spit-fhir:
  uv run spit-fhir --schema {{DBT_SCHEMA_NAME}} config/spitfhir.yaml

validate-fhir: run-pipeline
  just spit-fhir


cast-fhir:
  uv run scripts/plume.py --db-uri {{DB_URI}} --output output/fhir_resources.json
