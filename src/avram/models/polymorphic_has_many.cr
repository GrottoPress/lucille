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
#   include Lucille::PolymorphicHasMany
#
#   table :posts do
#     column title : String
#   end
#
#   polymorphic_has_many comments : Comment
# end
#
# class Comment < BaseModel
#   include Lucille::PolymorphicBelongsTo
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
# The column names are configurable:
#
# ```
# polymorphic_has_many reactions : Reaction,
#   kind_column: :subject_type,
#   id_column: :subject_id
# ```
#
# `kind_column` defaults to `kind` and `id_column` defaults to `kind_id`.
# Every read, count, and preload filters on BOTH columns.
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
# Union declarations such as `comments : Comment?` are rejected: the
# association is already many-cardinality, and a union would corrupt the
# generated API.
module Lucille::PolymorphicHasMany
  macro polymorphic_has_many(
    type_declaration,
    *,
    kind = nil,
    kind_column = :kind,
    id_column = :kind_id,
  )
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
    end
  end
end
