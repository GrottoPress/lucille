require "./polymorphic_belongs_to"
require "./polymorphic_has_many"
require "./polymorphic_has_one"

# One include for all of Lucille's polymorphic associations.
#
# Includes `Lucille::PolymorphicBelongsTo`, `Lucille::PolymorphicHasMany`, and
# `Lucille::PolymorphicHasOne`, plus the required `polymorphic_columns`
# declaration:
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
# `polymorphic_columns` declares the discriminator/id column pair once per
# model. Every `polymorphic_*` association macro on that model then reads the
# same pair instead of taking it per call.
#
# Arguments may be positional or named; both forms below are equivalent:
#
# ```
# polymorphic_columns :subject_type, :subject_id
# polymorphic_columns kind_column: :subject_type, id_column: :subject_id
# ```
#
# `polymorphic_columns` is required and must be called before the
# `polymorphic_*` association macros in the class body. The association macros
# raise a compile-time error when it has not been called.
#
# Call it in every model that uses a `polymorphic_*` association. The macros
# read the constants from the model itself, so a declaration on a base class is
# not inherited.
#
# The individual `Polymorphic*` modules are internal building blocks. Include
# `Lucille::Polymorphic` in your model, not those modules directly.
module Lucille::Polymorphic
  macro polymorphic_columns(kind_column, id_column)
    LUCILLE_POLYMORPHIC_KIND_COLUMN = {{ kind_column }}
    LUCILLE_POLYMORPHIC_ID_COLUMN = {{ id_column }}
  end

  include Lucille::PolymorphicBelongsTo
  include Lucille::PolymorphicHasMany
  include Lucille::PolymorphicHasOne
end
