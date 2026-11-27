class Post < BaseModel
  skip_default_columns

  primary_key id : Int64

  table :posts do
    column title : String
  end
end
