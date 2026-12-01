# Defines `belongs_to`-style methods for one member of a polymorphic
# discriminator/id pair.
#
# This is for models that store a shared discriminator and id column, rather
# than one nullable foreign key per association (as `Avram::Polymorphic` does).
#
# ```
# class Comment < BaseModel
#   include Lucille::Polymorphic
#
#   string_enum Kind do
#     Post
#     Photo
#   end
#
#   table :comments do
#     column kind : Comment::Kind
#     column kind_id : String?
#   end
#
#   polymorphic_columns :kind, :kind_id
#
#   polymorphic_belongs_to post : Post
#   polymorphic_belongs_to photo : Photo
# end
# ```
#
# `polymorphic_belongs_to post : Post` generates:
#
# - `post_id`
# - `post`, `post!`, and `post_preloaded?`
# - `post_query` and `post_count`
# - `BaseQuery#post_id(value)` and `BaseQuery#post_id(values)`
# - `BaseQuery.preload_post` and `BaseQuery#preload_post`
#
# This module only defines read and preload helpers. To write the
# association, set the discriminator and id columns explicitly:
#
# ```
# operation.kind.value = Comment::Kind.new(:post)
# operation.kind_id.value = post.id.to_s
# ```
#
# The discriminator value defaults to the associated model type:
# `Post` -> `:post`, and `Blog::Post` -> `:post`. Pass `kind:` explicitly
# when the stored value differs from that default.
#
# The discriminator and id columns are declared once per model with
# `polymorphic_columns`:
#
# ```
# polymorphic_columns kind_column: :subject_type, id_column: :subject_id
#
# polymorphic_belongs_to subject : Post, kind: :post
# ```
#
# `polymorphic_columns` is required and must appear before this macro. When it
# is missing, the macro raises a compile-time error.
#
# `kind_column` must use an enum (`enum` or `string_enum`). `id_column` must
# be a string column that the associated model's primary key adapter can
# parse.
#
# Joins are generated on `BaseQuery` too: `join_post` (alias for
# `inner_join_post`), `inner/left/right/full_join_post`, and `where_*`
# overloads that take a `Post::BaseQuery`. Chain `.results` on the returned
# query.
#
# The target primary key is cast to `::text` because the id column stores
# `post.id.to_s`. The discriminator is part of `ON`, so outer joins retain
# comments without a matching target. Joins are not deduplicated. Avram joins
# each table at most once. See the README for the SQL shape and index
# guidance.
#
# The model type must be a single type. Nilable declarations such as
# `post : Post?` are rejected because the association is already nilable: it
# depends on the discriminator value.
module Lucille::PolymorphicBelongsTo
  macro polymorphic_belongs_to(type_declaration, *, kind = nil)
    {% name = type_declaration.var %}

    {% if type_declaration.type.is_a?(Union) %}
      {% type_declaration.type.raise(
        "polymorphic_belongs_to expects a single model type, not a union"
      ) %}
    {% end %}

    {% model = type_declaration.type %}

    {% kind_value = kind || model.stringify
         .underscore
         .split("::").last
         .id
         .symbolize %}

    {% predicate = "#{kind_value.id}?".id %}

    {% unless @type.has_constant?(:LUCILLE_POLYMORPHIC_KIND_COLUMN) &&
      @type.has_constant?(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

      {% raise "Call `polymorphic_columns` before `polymorphic_belongs_to`." %}
    {% end %}

    {% kind_column = @type.constant(:LUCILLE_POLYMORPHIC_KIND_COLUMN) %}
    {% id_column = @type.constant(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

    polymorphic_belongs_to_impl(
      {{ name }},
      {{ model }},
      {{ kind_value }},
      {{ kind_column }},
      {{ id_column }},
      {{ predicate }}
    )
  end

  private macro polymorphic_belongs_to_impl(
    name,
    model,
    kind_value,
    kind_column,
    id_column,
    predicate
  )
    {% class_type = @type %}

    @[DB::Field(ignore: true)]
    getter? {{ name.id }}_preloaded : Bool = false

    @[DB::Field(ignore: true)]
    private getter _preloaded_{{ name.id }} : {{ model }}?

    def {{ name.id }}_id : {{ model }}::PrimaryKeyType?
      return unless {{ kind_column.id }}.{{ predicate }}
      {{ model }}::PrimaryKeyType.adapter.parse!({{ id_column.id }})
    end

    # Requires the association to be preloaded with
    # `{{ model }}::BaseQuery#preload_{{ name.id }}`, unless lazy loading is
    # enabled.
    def {{ name.id }} : {{ model }}?
      if {{ name.id }}_preloaded?
        @_preloaded_{{ name.id }}
      elsif lazy_load_enabled?
        {{ name.id }}!
      else
        raise Avram::LazyLoadError.new(self.class.name, {{ name.id.stringify }})
      end
    end

    # Lazy loads the association if it has not been preloaded.
    def {{ name.id }}! : {{ model }}?
      return @_preloaded_{{ name.id }} if {{ name.id }}_preloaded?
      {{ name.id }}_id.try { |id| {{ model }}::BaseQuery.new.find(id) }
    end

    # :nodoc:
    def __set_preloaded_{{ name.id }}(record : {{ model }}?)
      @{{ name.id }}_preloaded = true
      @_preloaded_{{ name.id }} = record
    end

    # Returns the association query, or an empty query when the record is of
    # another kind or `{{ id_column.id }}` is nil.
    def {{ name.id }}_query : {{ model }}::BaseQuery
      if id = {{ name.id }}_id
        {{ model }}::BaseQuery.new.id(id)
      else
        {{ model }}::BaseQuery.new.none
      end
    end

    def {{ name.id }}_count : Int64
      {{ name.id }}_id.nil? ? 0_i64 : 1_i64
    end

    class BaseQuery
      # Filters by this association's id and discriminator.
      def {{ name.id }}_id(value : {{ model }}::PrimaryKeyType) : self
        {{ kind_column.id }}({{ kind_value }}).{{ id_column.id }}(value.to_s)
      end

      # Filters by this association's ids and discriminator.
      def {{ name.id }}_id(
        values : Enumerable({{ model }}::PrimaryKeyType)
      ) : self
        {{ kind_column.id }}({{ kind_value }})
          .{{ id_column.id }}.in(values.map(&.to_s))
      end

      # Preloads this association for a single record.
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        force : Bool = false
      ) : {{ class_type }}
        preload_{{ name.id }}(record, {{ model }}::BaseQuery.new, force: force)
      end

      # Preloads this association for a single record using a custom query.
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        force : Bool = false
      ) : {{ class_type }}
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(record, modified_query, force: force)
      end

      # Preloads this association for a single record using a custom query.
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        preload_query : {{ model }}::BaseQuery,
        force : Bool = false
      ) : {{ class_type }}
        preload_{{ name.id }}([record], preload_query, force: force).first
      end

      # Preloads this association for multiple records.
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        force : Bool = false
      ) : Array({{ class_type }})
        preload_{{ name.id }}(records, {{ model }}::BaseQuery.new, force: force)
      end

      # Preloads this association for multiple records using a custom query.
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        force : Bool = false
      ) : Array({{ class_type }})
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(records, modified_query, force: force)
      end

      # Preloads this association for multiple records using a custom query.
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        preload_query : {{ model }}::BaseQuery,
        force : Bool = false
      ) : Array({{ class_type }})
        records.map do |record|
          next record if record.{{ name.id }}_preloaded? && !force

          preloaded = record.dup
          association = preloaded.{{ name.id }}_id.try do |id|
            preload_query.id(id).first?
          end

          preloaded.__set_preloaded_{{ name.id }}(association)
          preloaded
        end
      end

      # Preloads this association for all records in the query.
      def preload_{{ name.id }} : self
        preload_{{ name.id }}({{ model }}::BaseQuery.new)
      end

      # Preloads this association for all records in the query using a custom
      # query.
      def preload_{{ name.id }} : self
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(modified_query)
      end

      # Preloads this association for all records in the query. Records of
      # another kind are preloaded as `nil`.
      def preload_{{ name.id }}(
        preload_query : {{ model }}::BaseQuery = {{ model }}::BaseQuery.new, *,
        force : Bool = false
      ) : self
        add_preload do |records|
          ids = records.compact_map do |record|
            next if !force && record.{{ name.id }}_preloaded?
            record.{{ name.id }}_id
          end.uniq

          loaded = if ids.empty?
            {} of {{ model }}::PrimaryKeyType => Array({{ model }})
          else
            preload_query.id.in(ids).results.group_by(&.id)
          end

          records.each do |record|
            next if !force && record.{{ name.id }}_preloaded?

            id = record.{{ name.id }}_id
            association = id.try { |value| loaded[value]?.try(&.first?) }
            record.__set_preloaded_{{ name.id }}(association)
          end

          nil
        end

        self
      end

      # Joins the associated table. The current model is the child here, so the
      # equality is written child-key first: `"comments"."kind_id" =
      # "posts"."id"::text`, with the discriminator in the `ON` clause.
      def join_{{ name.id }} : self
        inner_join_{{ name.id }}
      end

      def join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        inner_join_{{ name.id }}(where_{{ name.id }})
      end

      def inner_join_{{ name.id }} : self
        join(
          Lucille::Join::Polymorphic.new(
            owner_table: {{ model }}.table_name,
            child_table: table_name,
            owner_primary_key: {{ model }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "INNER",
            owner_is_from: false,
          )
        )
      end

      def inner_join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        inner_join_{{ name.id }}.merge_query(where_{{ name.id }}.query)
      end

      def left_join_{{ name.id }} : self
        join(
          Lucille::Join::Polymorphic.new(
            owner_table: {{ model }}.table_name,
            child_table: table_name,
            owner_primary_key: {{ model }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "LEFT",
            owner_is_from: false,
          )
        )
      end

      def left_join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        left_join_{{ name.id }}.merge_query(where_{{ name.id }}.query)
      end

      def right_join_{{ name.id }} : self
        join(
          Lucille::Join::Polymorphic.new(
            owner_table: {{ model }}.table_name,
            child_table: table_name,
            owner_primary_key: {{ model }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "RIGHT",
            owner_is_from: false,
          )
        )
      end

      def right_join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        right_join_{{ name.id }}.merge_query(where_{{ name.id }}.query)
      end

      def full_join_{{ name.id }} : self
        join(
          Lucille::Join::Polymorphic.new(
            owner_table: {{ model }}.table_name,
            child_table: table_name,
            owner_primary_key: {{ model }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "FULL",
            owner_is_from: false,
          )
        )
      end

      def full_join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        full_join_{{ name.id }}.merge_query(where_{{ name.id }}.query)
      end

      private def __{{ name.id }}_join_kind_value : String
        {{ class_type }}::BaseQuery.new.{{ kind_column.id }}({{ kind_value }})
          .query.wheres.last.as(Avram::Where::Equal).value.as(String)
      end
    end
  end
end
