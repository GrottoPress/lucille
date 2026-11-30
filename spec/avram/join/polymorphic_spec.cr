require "../../spec_helper"

private def polymorphic_clause(
  owner_table : Avram::TableName = :posts,
  child_table : Avram::TableName = "comments",
  owner_primary_key : Symbol = :id,
  kind_column : Symbol = :kind,
  id_column : Symbol = :kind_id,
  kind_value : String = "Post",
  join_type_name : String = "INNER",
  owner_is_from : Bool = true,
) : Lucille::Join::Polymorphic
  Lucille::Join::Polymorphic.new(
    owner_table: owner_table,
    child_table: child_table,
    owner_primary_key: owner_primary_key,
    kind_column: kind_column,
    id_column: id_column,
    kind_value: kind_value,
    join_type_name: join_type_name,
    owner_is_from: owner_is_from,
  )
end

describe Lucille::Join::Polymorphic do
  describe "#to_sql" do
    it "emits the INNER JOIN clause in the has_many direction" do
      clause = polymorphic_clause(join_type_name: "INNER")

      expected = <<-SQL
        INNER JOIN comments ON "posts"."id"::text = "comments"."kind_id" \
        AND "comments"."kind" = 'Post'
        SQL

      clause.to_sql.should eq(expected)
    end

    it "changes only the join type prefix for LEFT, RIGHT, and FULL" do
      {"LEFT", "RIGHT", "FULL"}.each do |join_type|
        clause = polymorphic_clause(join_type_name: join_type)

        expected = <<-SQL
          #{join_type} JOIN comments ON "posts"."id"::text = \
          "comments"."kind_id" AND "comments"."kind" = 'Post'
          SQL

        clause.to_sql.should eq(expected)
      end
    end

    it "emits the INNER JOIN clause in the belongs_to direction" do
      clause = polymorphic_clause(owner_is_from: false)

      expected = <<-SQL
        INNER JOIN posts ON "comments"."kind_id" = "posts"."id"::text \
        AND "comments"."kind" = 'Post'
        SQL

      clause.to_sql.should eq(expected)
    end

    it "supports custom kind and id columns" do
      clause = polymorphic_clause(
        owner_table: :photos,
        child_table: "reactions",
        kind_column: :subject_type,
        id_column: :subject_id,
        kind_value: "Photo",
      )

      expected = <<-SQL
        INNER JOIN reactions ON "photos"."id"::text = \
        "reactions"."subject_id" AND "reactions"."subject_type" = 'Photo'
        SQL

      clause.to_sql.should eq(expected)
    end

    it "accepts symbol and string table names interchangeably" do
      clause = polymorphic_clause(owner_table: "posts", child_table: :comments)

      expected = <<-SQL
        INNER JOIN comments ON "posts"."id"::text = "comments"."kind_id" \
        AND "comments"."kind" = 'Post'
        SQL

      clause.to_sql.should eq(expected)
    end

    it "escapes single quotes in the kind value" do
      clause = polymorphic_clause(kind_value: "O'Reilly")

      expected = <<-SQL
        INNER JOIN comments ON "posts"."id"::text = "comments"."kind_id" \
        AND "comments"."kind" = 'O''Reilly'
        SQL

      clause.to_sql.should eq(expected)
    end
  end

  describe "#to" do
    it "returns the joined child table in the has_many direction" do
      clause = polymorphic_clause(owner_is_from: true)

      clause.to.to_s.should eq("comments")
    end

    it "returns the joined owner table in the belongs_to direction" do
      clause = polymorphic_clause(owner_is_from: false)

      clause.to.to_s.should eq("posts")
    end
  end
end
