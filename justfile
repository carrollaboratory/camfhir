_ensure_min_just_version := `min="1.51.0"; cur="$(just --version | cut -d' ' -f2)"; if [ "$(printf '%s\n%s\n' "$min" "$cur" | sort -V | head -n1)" != "$min" ]; then echo "just $cur is too old — this justfile requires just >= $min. See https://just.systems/man/en/pre-built-binaries.html" >&2; exit 1; fi`

set dotenv-load := true # Support for .env file

PROJECT_DIR := "dbt_transformations"
export ACCESS_MODEL_SCHEMA := "common_access_model"
export DBT_PROJECT_DIR := join(justfile_directory(), "dbt_transformations")
export DBT_PROFILES_DIR := DBT_PROJECT_DIR

# Export defaults so both Docker and dbt share the same values if .env omits them
export DBT_PG_HOST := env("INCLUDEWAREHOUSE_HOST", "localhost")
export DBT_PG_PORT := env("INCLUDEWAREHOUSE_PORT", "5432")
export DBT_PG_USER := env("INCLUDEWAREHOUSE_USERNAME", "postgres")
export DBT_PG_PASSWORD := env("INCLUDEWAREHOUSE_PASSWORD", "postgres")
export DBT_PG_DBNAME := env("INCLUDEWAREHOUSE_DATABASE", "cam")
export DBT_SCHEMA_NAME := env("INCLUDEWAREHOUSE_SCHEMA_NAME", ACCESS_MODEL_SCHEMA)


cam_version := "0.2.2"
cam_url     := "https://github.com/include-dcc/common-access-model/releases/download/v" + cam_version + "/common_access_model-" + cam_version + "-py3-none-any.whl"

# Basic list of commands and variable names as currently defined
help:
  @echo ----------------------------------
  @echo - Variables Defined
  @echo - CAM Version: {{cam_url}}
  @echo ----------------------------------
  @echo
  @just --list

# Install CAM wheel file, extract the test data into the right places and
# dbt's dependencies
setup: install-pgsql
  uv sync --upgrade-package "common_access_model @ {{cam_url}}"
  # cd dbt && uv run dbt deps

[working-directory(PROJECT_DIR)]
dbt-deps:
    uv run dbt deps
# dbt DEBUG
[working-directory(PROJECT_DIR)]
dbt-debug: start-pgsql
    uv run dbt debug

# dbt run
[working-directory(PROJECT_DIR)]
dbt-run: start-pgsql
    uv run dbt run

start-pgsql: install-pgsql
  docker start dbt-test-pg || true

stop-pgsql:
  docker stop dbt-test-pg || true

fixtures-tiny:
  uv run scripts/fixtures.py --config config/dev.yaml -p tiny

create-tiny: start-pgsql fixtures-tiny
  createdb -h localhost -U postgres cam_dbt_tiny 2>/dev/null || true
  psql service=cam -c "DROP SCHEMA IF EXISTS cam CASCADE" 2>/dev/null
  psql -h localhost -U postgres -d cam_dbt_tiny -v ON_ERROR_STOP=1 \
    -f fixtures/tiny/output/tiny/sql/cam_tiny.sql > /dev/null
  psql service=cam -c 'SELECT * FROM cam."Concept" LIMIT 5'

create-schema: start-pgsql
  psql service=dbt-test -c "DROP SCHEMA IF EXISTS {{ACCESS_MODEL_SCHEMA}} CASCADE; CREATE SCHEMA {{ACCESS_MODEL_SCHEMA}};"
  psql service=dbt-test -f tests/fixtures/sql/include_access_model.sql

install-pgsql:
  #!/usr/bin/env bash
  set -euo pipefail
  docker pull postgres:18.6
  if ! docker inspect  cam-dbt-pg > /dev/null 2>&1; then
    docker run -d --name cam-dbt-pg -e POSTGRES_HOST_AUTH_METHOD=trust \
    -p 127.0.0.1:5432:5432 postgres:18.6
  else
    echo "cam-dbt-pg already exists"
  fi
