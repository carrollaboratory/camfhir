select
  vocabulary_prefix::text as vocabulary_prefix,
  fhir_system::text       as fhir_system
from {{ source('cam', 'vocabulary') }}
