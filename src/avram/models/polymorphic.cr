require "./polymorphic_config"
require "./polymorphic_belongs_to"
require "./polymorphic_has_many"
require "./polymorphic_has_one"

# One include for all of Lucille's polymorphic associations.
#
# Includes `Lucille::PolymorphicBelongsTo`, `Lucille::PolymorphicHasMany`,
# `Lucille::PolymorphicHasOne`, and their column configuration
# (`polymorphic_columns`):
#
# ```
# class Reaction < BaseModel
#   include Lucille::Polymorphic
#
#   polymorphic_columns kind_column: :subject_type, id_column: :subject_id
#
#   polymorphic_belongs_to post : Post
#   polymorphic_belongs_to photo : Photo
# end
# ```
#
# The individual `Polymorphic*` modules remain available if only one
# association is needed. Include `Lucille::Polymorphic` when you need
# `polymorphic_columns` or more than one association.
module Lucille::Polymorphic
  include Lucille::Polymorphic::Config
  include Lucille::PolymorphicBelongsTo
  include Lucille::PolymorphicHasMany
  include Lucille::PolymorphicHasOne
end
