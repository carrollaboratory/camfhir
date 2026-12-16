select
  concept_curie::text     as concept_curie,
  vocabulary_prefix::text as vocabulary_prefix,
  concept_code::text      as concept_code,
  display::text           as display
from {{ source('cam', 'concept') }}
