{#-
  Generic tests used by the-caddie's generated properties
  (models/cam/common_access_model_sources.yml). Each returns the offending
  rows, so a passing test returns none. NULLs pass: not_null is its own test.
-#}

{#- Concept-ranged columns: a CURIE such as `MONDO:0008608`, never a URI. -#}
{% test curie_format(model, column_name) %}
select {{ column_name }}
from {{ model }}
where {{ column_name }} is not null
  and not {{ regex_match(column_name, curie_pattern() | trim) }}
{% endtest %}

{#- uri-ranged columns: scheme://... -#}
{% test valid_uri_format(model, column_name) %}
select {{ column_name }}
from {{ model }}
where {{ column_name }} is not null
  and not {{ regex_match(column_name, uri_pattern() | trim) }}
{% endtest %}

{#- uriorcurie-ranged columns: either form. -#}
{% test uri_or_curie_format(model, column_name) %}
select {{ column_name }}
from {{ model }}
where {{ column_name }} is not null
  and not {{ regex_match(column_name, uri_pattern() | trim) }}
  and not {{ regex_match(column_name, curie_pattern() | trim) }}
{% endtest %}

{#- GlobalID columns whose range is one of several ID types: the value starts
    with one of the allowed `xx-` prefixes, e.g. prefixes: [de-, ms-, ob-]. -#}
{% test accepted_id_prefix(model, column_name, prefixes) %}
select {{ column_name }}
from {{ model }}
where {{ column_name }} is not null
  and not (
    {%- for prefix in prefixes %}
    {{ column_name }} like '{{ prefix }}%'{% if not loop.last %} or{% endif %}
    {%- endfor %}
  )
{% endtest %}
