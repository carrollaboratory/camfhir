-- curie -> FHIR Coding {system, code, display}. Left-join any curie column here.
select
  c.concept_curie,
  jsonb_strip_nulls(jsonb_build_object(
    'system',  v.fhir_system,
    'code',    c.concept_curie, --c.concept_code,
    'display', c.display
  )) as coding
from {{ ref('stg_concept') }} as c
left join {{ ref('stg_vocabulary') }} as v
  on v.vocabulary_prefix = c.vocabulary_prefix
