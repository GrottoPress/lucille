require "../../spec_helper"

describe Lucille::PolymorphicBelongsTo do
  it "raises when the association is not preloaded" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.find(comment.id)

    expect_raises(Avram::LazyLoadError) do
      comment.post
    end

    comment.post!.should eq(post)
  end

  it "preloads the association for the matching kind" do
    post = PostFactory.create
    photo = PhotoFactory.create

    post_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    photo_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(photo.id.to_s)
    end

    Comment::BaseQuery.new
      .preload_post
      .find(post_comment.id)
      .post
      .should(eq post)

    Comment::BaseQuery.new
      .preload_photo
      .find(photo_comment.id)
      .photo
      .should(eq photo)
  end

  it "does not preload another kind's record with the same id" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.preload_post.find(comment.id)

    comment.post.should be_nil
    comment.post!.should be_nil
  end

  it "queries the association only for the matching kind and id" do
    post = PostFactory.create

    post_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    photo_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    missing_id_comment = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    post_comment.post_query.results.should eq([post])
    photo_comment.post_query.results.should be_empty
    missing_id_comment.post_id.should be_nil
    missing_id_comment.post_count.should eq(0_i64)
    missing_id_comment.post_query.results.should be_empty
  end

  it "skips already-preloaded records unless forced" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new
      .preload_post(Post::BaseQuery.new.none)
      .preload_post
      .find(comment.id)

    comment.post.should be_nil

    comment = Comment::BaseQuery.new
      .preload_post(Post::BaseQuery.new.none)
      .preload_post(force: true)
      .find(comment.id)

    comment.post.should eq(post)
  end

  it "preloads nil when there are no matching ids" do
    post = PostFactory.create

    photo_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    missing_id_comment = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    comments = Comment::BaseQuery.new
      .id.in([photo_comment.id, missing_id_comment.id])
      .preload_post
      .results
      .index_by(&.id)

    comments[photo_comment.id].post.should be_nil
    comments[photo_comment.id].post!.should be_nil
    comments[missing_id_comment.id].post.should be_nil
    comments[missing_id_comment.id].post!.should be_nil
  end

  it "shares the preloaded association for duplicate ids" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind_id(post.id.to_s)
    end

    comments = Comment::BaseQuery.new
      .id.in([comment1.id, comment2.id])
      .preload_post
      .results

    comments.each do |comment|
      comment.post.should eq(post)
    end
  end

  it "supports an explicit kind" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.preload_article.find(comment.id)

    comment.article.should eq(post)
    comment.article_id.should eq(post.id)
    comment.article_count.should eq(1_i64)
  end

  it "filters by association id and discriminator" do
    post = PostFactory.create
    photo = PhotoFactory.create

    post_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

     CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    Comment::BaseQuery.new.post_id(post.id).results.should eq([post_comment])
    Comment::BaseQuery.new.photo_id(photo.id).results.should be_empty
    Comment::BaseQuery.new.post_id([post.id]).results.should eq([post_comment])

    Comment::BaseQuery.new
      .post_id(post.id.to_s)
      .results
      .should(eq [post_comment])

    Comment::BaseQuery.new
      .post_id([post.id.to_s])
      .results
      .should(eq [post_comment])
  end

  it "exposes the preloaded state" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.find(comment.id)
    comment.post_preloaded?.should be_false

    comment = Comment::BaseQuery.new.preload_post.find(comment.id)
    comment.post_preloaded?.should be_true
  end

  it "preloads a single record with the query class" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.find(comment.id)
    preloaded = Comment::BaseQuery.preload_post(comment)

    preloaded.post.should eq(post)
    preloaded.post_preloaded?.should be_true
  end

  it "preloads multiple records with the query class" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comments = Comment::BaseQuery.new.id.in([comment.id]).results
    preloaded = Comment::BaseQuery.preload_post(comments)

    preloaded.first.post.should eq(post)
    preloaded.first.post_preloaded?.should be_true
  end

  it "accepts a preload query block with the query class" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    single = Comment::BaseQuery.preload_post(comment) do |query|
      query.id(post.id)
    end

    multiple = Comment::BaseQuery.preload_post([comment]) do |query|
      query.id(post.id)
    end

    single.post.should eq(post)
    multiple.first.post.should eq(post)
  end

  it "accepts a preload query block" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new
      .preload_post(&.id post.id)
      .find(comment.id)

    comment.post.should eq(post)
  end

  it "lazy loads when lazy loading is enabled" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.find(comment.id)

    Avram.temp_config(lazy_load_enabled: true) do
      comment.post.should eq(post)
    end
  end

  it "raises when the associated record is missing on lazy load" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment = Comment::BaseQuery.new.find(comment.id)
    post.delete

    expect_raises(Avram::RecordNotFoundError) do
      comment.post!
    end
  end

  it "supports custom discriminator and id columns" do
    post = PostFactory.create

    reaction = ReactionFactory.create do |factory|
      factory.subject_type(:post)
      factory.subject_id(post.id.to_s)
    end

    reaction = Reaction::BaseQuery.new.preload_post.find(reaction.id)

    reaction.post.should eq(post)
    reaction.post_id.should eq(post.id)
    Reaction::BaseQuery.new.post_id(post.id).results.should eq([reaction])
  end

  it "generates the exact inner join statement for post" do
    expected = <<-SQL
      SELECT "comments"."id", "comments"."kind", "comments"."kind_id", \
        "comments"."body" FROM comments INNER JOIN posts \
        ON "comments"."kind_id" = "posts"."id"::text \
        AND "comments"."kind" = 'Post'
      SQL

    Comment::BaseQuery.new.inner_join_post.query.statement.should eq(expected)
    Comment::BaseQuery.new.join_post.query.statement.should eq(expected)
  end

  it "generates the left, right, and full join clauses for post" do
    on_sql = <<-SQL
      ON "comments"."kind_id" = "posts"."id"::text \
      AND "comments"."kind" = 'Post'
      SQL

    Comment::BaseQuery.new
      .left_join_post
      .query
      .statement
      .should(contain "LEFT JOIN posts #{on_sql}")

    Comment::BaseQuery.new
      .right_join_post
      .query
      .statement
      .should(contain "RIGHT JOIN posts #{on_sql}")

    Comment::BaseQuery.new
      .full_join_post
      .query
      .statement
      .should(contain "FULL JOIN posts #{on_sql}")
  end

  it "joins photos with the photo discriminator" do
    statement = Comment::BaseQuery.new.join_photo.query.statement

    join_sql = <<-SQL
      INNER JOIN photos ON "comments"."kind_id" = "photos"."id"::text \
      AND "comments"."kind" = 'Photo'
      SQL

    statement.should contain(join_sql)
    statement.should_not contain("JOIN posts")
  end

  it "returns only comments with a matching post on inner joins" do
    post = PostFactory.create

    matching_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    # Same id as a post, but the discriminator does not match.
    wrong_kind_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    # No id at all: the factory omits it by default.
    nil_id_comment = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    ids = [matching_comment.id, wrong_kind_comment.id, nil_id_comment.id]

    comments = Comment::BaseQuery.new.id.in(ids).join_post.results

    comments.map(&.id).should(eq [matching_comment.id])
    comments.map(&.post_id).should(eq [post.id])

    Comment::BaseQuery.new.id.in(ids)
      .inner_join_post.results
      .map(&.id)
      .should(eq [matching_comment.id])
  end

  it "returns the joined photo for a photo comment" do
    photo = PhotoFactory.create
    post = PostFactory.create

    photo_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(photo.id.to_s)
    end

    post_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    ids = [photo_comment.id, post_comment.id]

    Comment::BaseQuery.new.id.in(ids)
      .join_photo.results
      .map(&.id)
      .should(eq [photo_comment.id])
  end

  it "retains all comments when chaining results on left joins" do
    post = PostFactory.create

    matching_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    # Same id as a post, but the discriminator does not match.
    wrong_kind_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    # No id at all: the factory omits it by default.
    nil_id_comment = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    ids = [matching_comment.id, wrong_kind_comment.id, nil_id_comment.id]

    result_ids = Comment::BaseQuery.new.id.in(ids)
      .left_join_post.results
      .map(&.id)

    result_ids.size.should eq(3)
    result_ids.should contain(matching_comment.id)
    result_ids.should contain(wrong_kind_comment.id)
    result_ids.should contain(nil_id_comment.id)
  end

  it "merges a post query filter into the join" do
    special_post = PostFactory.create do |factory|
      factory.title("Special")
    end
    other_post = PostFactory.create

    special_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(special_post.id.to_s)
    end

    other_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(other_post.id.to_s)
    end

    query = Comment::BaseQuery.new
      .join_post(Post::BaseQuery.new.title("Special"))

    join_sql = <<-SQL
      INNER JOIN posts ON "comments"."kind_id" = "posts"."id"::text \
      AND "comments"."kind" = 'Post'
      SQL

    query.query.statement.should contain(join_sql)
    query.query.statement.should contain("WHERE")
    query.query.statement.should contain(%("posts"."title" = $1))

    ids = [special_comment.id, other_comment.id]

    Comment::BaseQuery.new.id.in(ids)
      .join_post(Post::BaseQuery.new.title("Special"))
      .results
      .map(&.id)
      .should(eq [special_comment.id])
  end

  it "does not mutate the original query when joining" do
    original = Comment::BaseQuery.new
    statement = original.query.statement

    original.join_post
    original.left_join_photo

    original.query.statement.should eq(statement)
    original.query.statement.should_not contain("JOIN")
  end

  it "generates the same join for aliases and the default association" do
    post_sql = Comment::BaseQuery.new.join_post.query.statement

    Comment::BaseQuery.new.join_article.query.statement.should eq(post_sql)
    Comment::BaseQuery.new.join_entry.query.statement.should eq(post_sql)
  end

  it "adds one join for associations targeting the same table" do
    # Avram dedupes joins by target table, so joining both `post` and `article`
    # (both targeting posts) adds only the first join.
    statement = Comment::BaseQuery.new.join_post.join_article.query.statement

    statement.scan(/JOIN posts/).size.should eq(1)
  end

  it "emits the custom discriminator and id columns for reaction joins" do
    statement = Reaction::BaseQuery.new.join_photo.query.statement

    photo_join_sql = <<-SQL
      INNER JOIN photos ON "reactions"."subject_id" = "photos"."id"::text \
      AND "reactions"."subject_type" = 'Photo'
      SQL

    post_join_sql = <<-SQL
      INNER JOIN posts ON "reactions"."subject_id" = "posts"."id"::text \
      AND "reactions"."subject_type" = 'Post'
      SQL

    statement.should contain(photo_join_sql)

    Reaction::BaseQuery.new
      .join_post
      .query
      .statement
      .should(contain post_join_sql)
  end

  it "returns the correct target for reaction joins" do
    photo = PhotoFactory.create
    post = PostFactory.create

    photo_reaction = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(photo.id.to_s)
    end

    post_reaction = ReactionFactory.create do |factory|
      factory.subject_type(:post)
      factory.subject_id(post.id.to_s)
    end

    ids = [photo_reaction.id, post_reaction.id]

    Reaction::BaseQuery.new.id.in(ids)
      .join_photo.results
      .map(&.id)
      .should(eq [photo_reaction.id])

    Reaction::BaseQuery.new.id.in(ids)
      .join_post.results
      .map(&.id)
      .should(eq [post_reaction.id])
  end
end
