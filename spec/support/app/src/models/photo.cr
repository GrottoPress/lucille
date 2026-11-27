class Photo < BaseModel
  include Lucille::PolymorphicHasMany
  include Lucille::PolymorphicHasOne

  skip_default_columns

  primary_key id : Int64

  table :photos do
    column caption : String
  end

  polymorphic_has_many reactions : Reaction,
    kind_column: :subject_type,
    id_column: :subject_id

  polymorphic_has_one reaction : Reaction,
    kind_column: :subject_type,
    id_column: :subject_id
end
