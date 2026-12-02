# Defines `has_one`-style methods for reading a single child that shares a
# polymorphic discriminator/id pair. It is the singular reverse of
# `Lucille::PolymorphicBelongsTo`.
#
# The pair is declared on the CHILD (the `polymorphic_belongs_to` side) and
# deduced by this macro:
#
# ```
# class Post < BaseModel
#   include Lucille::Polymorphic
#
#   polymorphic_has_one comment : Comment
# end
#
# # Comment stores `kind : Comment::Kind` and `kind_id : String?` and declares
# # `polymorphic_columns :kind, :kind_id`.
# ```
#
# Generates `comment`, `comment!`, and `comment_preloaded?`; `comment_query` and
# `comment_count`; `BaseQuery#preload_comment` and `BaseQuery.preload_comment`,
# plus join helpers.
#
# Always nilable. `comment` returns `Comment?` and raises `Avram::LazyLoadError`
# when not preloaded with lazy loading disabled; owners without a child get
# `nil`.
#
# IMPORTANT: at most one matching row per owner is assumed. A `UNIQUE` index on
# `(kind_column, id_column)` is REQUIRED for correctness; with duplicates the
# first row wins and the rest are silently dropped.
#
# The discriminator defaults to the OWNER class name, not the association or
# child name (`Post` -> `:post`, `Blog::Post` -> `:post`); pass `kind:` to
# override. `kind_column` must be an enum containing that value and
# `id_column` a string-compatible column holding the child key as text.
#
# Reading only; the child operation writes both columns (see
# `Lucille::PolymorphicBelongsTo`).
#
# Joins: `join_comment` (alias for `inner_join_comment`),
# `inner/left/right/full_join_comment`, and overloads of each that take a
# `Comment::BaseQuery` to merge a where clause. The discriminator is part of
# `ON`, the owner key is cast to text, and joins are not deduplicated.
#
# Union declarations (`comment : Comment?`) are rejected; the association is
# already nilable.
#
# Deduces the pair from the child's `polymorphic_columns`; see
# `Lucille::Polymorphic`.
module Lucille::PolymorphicHasOne
  macro polymorphic_has_one(type_declaration, *, kind = nil)
    {% name = type_declaration.var %}

    {% if type_declaration.type.is_a?(Union) %}
      {% type_declaration.type.raise(
         "polymorphic_has_one expects a single model type, not a union"
       ) %}
    {% end %}

    {% model = type_declaration.type %}

    macro finished
      polymorphic_has_one_from_columns(
        {{ name }},
        {{ model }},
        {{ kind }}
      )
    end
  end

  private macro polymorphic_has_one_from_columns(name, model, kind)
    {% model = model.resolve %}

    {% unless model.has_constant?(:LUCILLE_POLYMORPHIC_KIND_COLUMN) &&
      model.has_constant?(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

      {% raise "Call `polymorphic_columns` on #{model} before using \
        `polymorphic_has_one` on #{@type}." %}
    {% end %}

    {% kind_column = model.constant(:LUCILLE_POLYMORPHIC_KIND_COLUMN) %}
    {% id_column = model.constant(:LUCILLE_POLYMORPHIC_ID_COLUMN) %}

    {% if kind.is_a?(NilLiteral) %}
      {% kind_value = @type.name.underscore.split("::").last.id.symbolize %}
    {% else %}
      {% kind_value = kind %}
    {% end %}

    polymorphic_has_one_impl(
      {{ name }},
      {{ model }},
      {{ kind_value }},
      {{ kind_column }},
      {{ id_column }}
    )
  end

  private macro polymorphic_has_one_impl(
    name,
    model,
    kind_value,
    kind_column,
    id_column,
  )
    {% class_type = @type %}

    @[DB::Field(ignore: true)]
    @_preloaded_{{ name.id }} : {{ model }}?

    @[DB::Field(ignore: true)]
    getter? {{ name.id }}_preloaded : Bool = false

    # :nodoc:
    def __set_preloaded_{{ name.id }}(record : {{ model }}?)
      @{{ name.id }}_preloaded = true
      @_preloaded_{{ name.id }} = record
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
        raise Avram::LazyLoadError.new(self.class.name, {{ name.stringify }})
      end
    end

    # Lazy loads the association if it has not been preloaded.
    def {{ name.id }}! : {{ model }}?
      return @_preloaded_{{ name.id }} if {{ name.id }}_preloaded?
      {{ name.id }}_query.first?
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
      # polymorphic_has_many.cr.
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
            loaded[record.id.to_s]?.try(&.first?)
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
              loaded[record.id.to_s]?.try(&.first?)
            )
          end

          nil
        end

        self
      end

      # Has-one joins add no `LIMIT` and no dedupe. At most one row per owner is
      # guaranteed only by the documented unique index on
      # `(kind_column, id_column)`; without it, joins can return duplicates.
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
