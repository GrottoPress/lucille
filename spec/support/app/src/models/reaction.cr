class Reaction < BaseModel
  include Lucille::PolymorphicBelongsTo

  string_enum SubjectType do
    Post
    Photo
  end

  skip_default_columns

  primary_key id : Int64

  table :reactions do
    column subject_type : Reaction::SubjectType
    column subject_id : String?
    column emoji : String
  end

  polymorphic_belongs_to post : Post,
    kind: :post,
    kind_column: :subject_type,
    id_column: :subject_id

  polymorphic_belongs_to photo : Photo,
    kind: :photo,
    kind_column: :subject_type,
    id_column: :subject_id
end
