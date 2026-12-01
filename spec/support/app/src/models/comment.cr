class Comment < BaseModel
  include Lucille::Polymorphic

  string_enum Kind do
    Post
    Photo
  end

  skip_default_columns

  primary_key id : Int64

  table :comments do
    column kind : Comment::Kind
    column kind_id : String?
    column body : String
  end

  polymorphic_columns :kind, :kind_id

  polymorphic_belongs_to post : Post
  polymorphic_belongs_to photo : Photo
  polymorphic_belongs_to article : Post, kind: :post
  polymorphic_belongs_to entry : Post
end
