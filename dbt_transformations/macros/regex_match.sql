{#-
  regex_match(expr, pattern): true when `expr` matches the regular expression.

  Postgres and DuckDB spell this differently, so it goes through
  adapter.dispatch: dbt calls <adapter>__regex_match if it exists, else
  default__regex_match. Use the same pattern for any other SQL that differs
  between the two (jsonb building, for instance).
-#}
{% macro regex_match(expr, pattern) -%}
  {{ return(adapter.dispatch('regex_match')(expr, pattern)) }}
{%- endmacro %}

{% macro default__regex_match(expr, pattern) -%}
  ({{ expr }} ~ '{{ pattern }}')
{%- endmacro %}

{% macro duckdb__regex_match(expr, pattern) -%}
  regexp_full_match({{ expr }}, '{{ pattern }}')
{%- endmacro %}

{#- Patterns for the generic format tests (tests/generic/). Both are anchored. -#}
{% macro curie_pattern() -%}
  ^[A-Za-z_][A-Za-z0-9_.-]*:[^/[:space:]][^[:space:]]*$
{%- endmacro %}

{#- scheme://... or a URN (urn:oid:2.16.840.1.113883.6.238, the FHIR system for
    CDC race and ethnicity). Not any scheme:..., which would accept CURIEs too. -#}
{% macro uri_pattern() -%}
  ^([A-Za-z][A-Za-z0-9+.-]*://[^[:space:]]+|urn:[A-Za-z0-9][A-Za-z0-9-]*:[^[:space:]]+)$
{%- endmacro %}
