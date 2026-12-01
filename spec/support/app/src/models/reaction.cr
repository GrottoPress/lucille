class Reaction < BaseModel
  include Lucille::Polymorphic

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

  polymorphic_columns kind_column: :subject_type, id_column: :subject_id

  polymorphic_belongs_to post : Post, kind: :post
  polymorphic_belongs_to photo : Photo, kind: :photo
end
