class CreatePolymorphicModels::V20261126180000 < Avram::Migrator::Migration::V1
  def migrate
    create :posts do
      primary_key id : Int64

      add title : String
    end

    create :photos do
      primary_key id : Int64

      add caption : String
    end

    create :comments do
      primary_key id : Int64

      add kind : String
      add kind_id : String?
      add body : String
    end

    create :reactions do
      primary_key id : Int64

      add subject_type : String
      add subject_id : String?
      add emoji : String
    end
  end

  def rollback
    drop :reactions
    drop :comments
    drop :photos
    drop :posts
  end
end
