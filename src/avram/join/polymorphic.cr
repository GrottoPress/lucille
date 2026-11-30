module Lucille::Join
  # Polymorphic joins can't be expressed with `Avram::Join::SqlClause`'s single
  # equality, so `to_sql` is overridden: the kind discriminator adds an `AND`
  # predicate, the owner primary key needs a `::text` cast to match the stored
  # `id.to_s` value, and the equality column order depends on the join
  # direction. `to` is inherited for Avram's join dedupe, and `to_column` is
  # left alone since one column expression cannot carry any of that.
  class Polymorphic < Avram::Join::SqlClause
    def initialize(
      owner_table : Avram::TableName,
      child_table : Avram::TableName,
      owner_primary_key : Symbol,
      kind_column : Symbol,
      id_column : Symbol,
      kind_value : String,
      join_type_name : String,
      owner_is_from : Bool,
    )
      @owner_table = owner_table
      @child_table = child_table
      @owner_primary_key = owner_primary_key
      @kind_column = kind_column
      @id_column = id_column
      @kind_value = kind_value
      @join_type = join_type_name
      @owner_is_from = owner_is_from

      super(
        from: owner_is_from ? owner_table : child_table,
        to: owner_is_from ? child_table : owner_table,
      )
    end

    def join_type : String
      @join_type
    end

    def to_sql : String
      String.build do |sql|
        sql << "#{join_type} JOIN #{to} ON "
        if @owner_is_from
          sql << quote(@owner_table, @owner_primary_key) << "::text = "
          sql << quote(@child_table, @id_column)
        else
          sql << quote(@child_table, @id_column) << " = "
          sql << quote(@owner_table, @owner_primary_key) << "::text"
        end
        sql << " AND " << quote(@child_table, @kind_column)
        sql << " = " << literal(@kind_value)
      end
    end

    private def quote(table : Avram::TableName, column : Symbol) : String
      %("#{table}"."#{column}")
    end

    private def literal(value : String) : String
      "'#{value.gsub("'", "''")}'"
    end
  end
end
