require "./polymorphic_belongs_to"
require "./polymorphic_has_many"
require "./polymorphic_has_one"

# One include for all of Lucille's polymorphic associations.
#
# ```
# class Reaction < BaseModel
#   include Lucille::Polymorphic
#
#   polymorphic_columns :subject_type, :subject_id
#
#   polymorphic_belongs_to post : Post
#   polymorphic_belongs_to photo : Photo
# end
# ```
#
# `polymorphic_columns` declares the discriminator/id pair once per model. It is
# required, must appear before the association macros (which raise at compile
# time otherwise), and must be repeated in each model; a base-class declaration
# is not inherited. Arguments may be positional or named.
#
# The individual `Polymorphic*` modules are internal; include this module.
module Lucille::Polymorphic
  macro polymorphic_columns(kind_column, id_column)
    LUCILLE_POLYMORPHIC_KIND_COLUMN = {{ kind_column }}
    LUCILLE_POLYMORPHIC_ID_COLUMN = {{ id_column }}
  end

  include Lucille::PolymorphicBelongsTo
  include Lucille::PolymorphicHasMany
  include Lucille::PolymorphicHasOne
end
