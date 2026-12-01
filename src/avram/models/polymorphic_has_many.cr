# Defines `has_many`-style methods for reading children that share a
# polymorphic discriminator/id pair.
#
# This is for models that store a shared discriminator and id column, rather
# than one nullable foreign key per association (as `Avram::Polymorphic` does).
#
# The pair is declared on the OWNER of the association and read from the
# child model:
#
# ```
# class Post < BaseModel
#   include Lucille::Polymorphic
#
#   table :posts do
#     column title : String
#   end
#
#   polymorphic_columns :kind, :kind_id
#
#   polymorphic_has_many comments : Comment
# end
#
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
# end
# ```
#
# `polymorphic_has_many comments : Comment` generates:
#
# - `comments`, `comments!`, and `comments_preloaded?`
# - `comments_query` and `comments_count`
# - `BaseQuery#preload_comments` and `BaseQuery.preload_comments`
#
# The result is always an array. `comments` returns `Array(Comment)` and
# raises `Avram::LazyLoadError` when the association is not preloaded and lazy
# loading is disabled; it never returns `nil`. Owners without children return
# an empty array.
#
# The discriminator value defaults to the OWNER class name, not to the
# association name and not to the child class name: `Post` -> `:post`, and
# `Blog::Post` -> `:post`. Pass it explicitly when it differs:
#
# ```
# polymorphic_has_many blog_posts : Comment, kind: :post
# ```
#
# The discriminator and id columns are declared once per model with
# `polymorphic_columns`:
#
# ```
# polymorphic_columns kind_column: :subject_type, id_column: :subject_id
#
# polymorphic_has_many reactions : Reaction
# ```
#
# `polymorphic_columns` is required and must appear before this macro. When it
# is missing, the macro raises a compile-time error. Every read, count, and
# preload filters on BOTH columns.
#
# `kind_column` must use an enum (`enum` or `string_enum`) whose values include
# the derived or declared owner discriminator. The discriminator is passed as a
# symbol, and that only parses because the string enum adapter defines
# `parse(Symbol)`. `id_column` must be a string-compatible column that holds the
# child's primary key as text.
#
# This module only defines read and preload helpers; writing the association is
# the child operation's job:
#
# ```
# operation.kind.value = Comment::Kind.new(:post)
# operation.kind_id.value = post.id.to_s
# ```
#
# Joins are generated on `BaseQuery` too: `join_comments` (alias for
# `inner_join_comments`), `inner/left/right/full_join_comments`, and
# `where_*` overloads that take a `Comment::BaseQuery`. Chain `.results` on
# the returned query.
#
# The owner primary key is cast to `::text` because the id column stores
# `owner.id.to_s`. The discriminator is part of `ON`, so outer joins retain
# owners without a matching child. Has-many joins return one row per child
# and are not deduplicated. Avram joins each table at most once. See the
# README for the SQL shape and index guidance.
#
# Union declarations such as `comments : Comment?` are rejected: the
# association is already many-cardinality, and a union would corrupt the
# generated API.
module Lucille::PolymorphicHasMany
  macro polymorphic_has_many(type_declaration, *, kind = nil)
    {% name = type_declaration.var %}

    {% if type_declaration.type.is_a?(Union) %}
      {% type_declaration.type.raise(
         "polymorphic_has_many expects a single model type, not a union"
       ) %}
    {% end %}

    {% model = type_declaration.type %}

    {% kind_value = kind || @type.name
      .underscore
      .split("::").last
      .id
      .symbolize %}

    {% unless @type.has_constant?(:LUCILLE_POLYMORPHIC_KIND_COLUMN) &&
      @type.has_constant?(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

      {% raise "Call `polymorphic_columns` before `polymorphic_has_many`." %}
    {% end %}

    {% kind_column = @type.constant(:LUCILLE_POLYMORPHIC_KIND_COLUMN) %}
    {% id_column = @type.constant(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

    polymorphic_has_many_impl(
      {{ name }},
      {{ model }},
      {{ kind_value }},
      {{ kind_column }},
      {{ id_column }}
    )
  end

  private macro polymorphic_has_many_impl(
    name,
    model,
    kind_value,
    kind_column,
    id_column,
  )
    {% class_type = @type %}

    @[DB::Field(ignore: true)]
    @_preloaded_{{ name.id }} : Array({{ model }})?

    @[DB::Field(ignore: true)]
    getter? {{ name.id }}_preloaded : Bool = false

    # :nodoc:
    def __set_preloaded_{{ name.id }}(records : Array({{ model }}))
      @{{ name.id }}_preloaded = true
      @_preloaded_{{ name.id }} = records
    end

    # Requires the association to be preloaded with
    # `{{ model }}::BaseQuery#preload_{{ name.id }}`, unless lazy loading is
    # enabled.
    def {{ name.id }} : Array({{ model }})
      @_preloaded_{{ name.id }} || maybe_lazy_load_{{ name.id }} ||
        raise Avram::LazyLoadError.new(self.class.name, {{ name.stringify }})
    end

    # Lazy loads the association if it has not been preloaded.
    def {{ name.id }}! : Array({{ model }})
      @_preloaded_{{ name.id }} || {{ name.id }}_query.results
    end

    private def maybe_lazy_load_{{ name.id }} : Array({{ model }})?
      {{ name.id }}! if lazy_load_enabled?
    end

    # Returns the association query, filtered by discriminator and id.
    def {{ name.id }}_query : {{ model }}::BaseQuery
      {{ model }}::BaseQuery.new
        .{{ kind_column.id }}({{ kind_value }})
        .{{ id_column.id }}(id.to_s)
    end

    def {{ name.id }}_count : Int64
      {{ name.id }}_query.select_count
    end

    class BaseQuery
      # single: force only
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        force : Bool = false
      ) : {{ class_type }}
        preload_{{ name.id }}([record], force: force).first
      end

      # single: block
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        force : Bool = false
      ) : {{ class_type }}
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(record, modified_query, force: force)
      end

      # single: custom query
      def self.preload_{{ name.id }}(
        record : {{ class_type }},
        preload_query : {{ model }}::BaseQuery,
        force : Bool = false
      ) : {{ class_type }}
        preload_{{ name.id }}([record], preload_query, force: force).first
      end

      # multiple: force only
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        force : Bool = false
      ) : Array({{ class_type }})
        preload_{{ name.id }}(records, {{ model }}::BaseQuery.new, force: force)
      end

      # multiple: block. This signature is intentionally identical to the
      # force-only overload above; Crystal resolves by block presence, matching
      # polymorphic_belongs_to.cr.
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        force : Bool = false
      ) : Array({{ class_type }})
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(records, modified_query, force: force)
      end

      # multiple: custom query (batch implementation)
      def self.preload_{{ name.id }}(
        records : Enumerable({{ class_type }}),
        preload_query : {{ model }}::BaseQuery,
        force : Bool = false
      ) : Array({{ class_type }})
        ids = records.compact_map do |record|
          next if !force && record.{{ name.id }}_preloaded?
          record.id.to_s
        end.uniq

        loaded = if ids.empty?
          {} of String => Array({{ model }})
        else
          preload_query
            .{{ kind_column.id }}({{ kind_value }})
            .{{ id_column.id }}.in(ids)
            .results
            .group_by(&.{{ id_column.id }}.to_s)
        end

        records.map do |record|
          next record if !force && record.{{ name.id }}_preloaded?

          preloaded = record.dup
          preloaded.__set_preloaded_{{ name.id }}(
            loaded[record.id.to_s]? || [] of {{ model }}
          )
          preloaded
        end
      end

      def preload_{{ name.id }} : self
        preload_{{ name.id }}({{ model }}::BaseQuery.new)
      end

      def preload_{{ name.id }} : self
        modified_query = yield {{ model }}::BaseQuery.new
        preload_{{ name.id }}(modified_query)
      end

      def preload_{{ name.id }}(
        preload_query : {{ model }}::BaseQuery = {{ model }}::BaseQuery.new, *,
        force : Bool = false
      ) : self
        add_preload do |records|
          ids = records.compact_map do |record|
            next if !force && record.{{ name.id }}_preloaded?
            record.id.to_s
          end.uniq

          loaded = if ids.empty?
            {} of String => Array({{ model }})
          else
            preload_query.{{ kind_column.id }}({{ kind_value }})
              .{{ id_column.id }}.in(ids)
              .results
              .group_by(&.{{ id_column.id }}.to_s)
          end

          records.each do |record|
            next if !force && record.{{ name.id }}_preloaded?

            record.__set_preloaded_{{ name.id }}(
              loaded[record.id.to_s]? || [] of {{ model }}
            )
          end

          nil
        end

        self
      end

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
            owner_table: table_name,
            child_table: {{ model }}.table_name,
            owner_primary_key: {{ class_type }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "INNER",
            owner_is_from: true,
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
            owner_table: table_name,
            child_table: {{ model }}.table_name,
            owner_primary_key: {{ class_type }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "LEFT",
            owner_is_from: true,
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
            owner_table: table_name,
            child_table: {{ model }}.table_name,
            owner_primary_key: {{ class_type }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "RIGHT",
            owner_is_from: true,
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
            owner_table: table_name,
            child_table: {{ model }}.table_name,
            owner_primary_key: {{ class_type }}.primary_key_name || :id,
            kind_column: {{ kind_column }},
            id_column: {{ id_column }},
            kind_value: __{{ name.id }}_join_kind_value,
            join_type_name: "FULL",
            owner_is_from: true,
          )
        )
      end

      def full_join_{{ name.id }}(
        where_{{ name.id }} : {{ model }}::BaseQuery
      ) : self
        full_join_{{ name.id }}.merge_query(where_{{ name.id }}.query)
      end

      private def __{{ name.id }}_join_kind_value : String
        {{ model }}::BaseQuery.new.{{ kind_column.id }}({{ kind_value }})
          .query.wheres.last.as(Avram::Where::Equal).value.as(String)
      end
    end
  end
end
