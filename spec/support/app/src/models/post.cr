class Post < BaseModel
  include Lucille::PolymorphicHasMany
  include Lucille::PolymorphicHasOne

  skip_default_columns

  primary_key id : Int64

  table :posts do
    column title : String
  end

  polymorphic_has_many comments : Comment
  polymorphic_has_one comment : Comment
end
