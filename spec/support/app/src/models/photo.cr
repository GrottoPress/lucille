class Photo < BaseModel
  include Lucille::Polymorphic

  skip_default_columns

  primary_key id : Int64

  table :photos do
    column caption : String
  end

  polymorphic_columns :subject_type, :subject_id

  polymorphic_has_many reactions : Reaction
  polymorphic_has_one reaction : Reaction
end
