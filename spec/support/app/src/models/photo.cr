class Photo < BaseModel
  skip_default_columns

  primary_key id : Int64

  table :photos do
    column caption : String
  end
end
