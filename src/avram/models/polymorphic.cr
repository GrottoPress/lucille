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
# `polymorphic_columns` declares the discriminator/id pair on the model that
# stores those columns. It must appear before that model's
# `polymorphic_belongs_to` associations, and it is not inherited from a base
# class.
#
# The reverse associations deduce the pair from the target model, so an owner
# does not repeat it:
#
# ```
# class Post < BaseModel
#   include Lucille::Polymorphic
#
#   polymorphic_has_many comments : Comment
#   polymorphic_has_one comment : Comment
# end
# ```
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
