# Shared column configuration for Lucille's polymorphic associations.
#
# The discriminator/id column pair is declared once per model with
# `polymorphic_columns`. Every `polymorphic_*` association macro on that model
# then reads the same pair instead of taking it per call:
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
# Arguments may be positional or named; both forms below are equivalent:
#
# ```
# polymorphic_columns :subject_type, :subject_id
# polymorphic_columns kind_column: :subject_type, id_column: :subject_id
# ```
#
# `polymorphic_columns` must be called before the `polymorphic_*` association
# macros in the class body. When it is not called, the association macros fall
# back to `kind` and `kind_id`.
module Lucille::Polymorphic
  module Config
    macro polymorphic_columns(kind_column = :kind, id_column = :kind_id)
      LUCILLE_POLYMORPHIC_KIND_COLUMN = {{ kind_column }}
      LUCILLE_POLYMORPHIC_ID_COLUMN = {{ id_column }}
    end
  end
end
