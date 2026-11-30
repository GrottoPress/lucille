require "../../spec_helper"

describe Lucille::PolymorphicHasOne do
  it "raises when the association is not preloaded" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    expect_raises(Avram::LazyLoadError) do
      post.comment
    end

    post.comment!.should eq(comment)
  end

  it "returns the matching child for a preloaded owner" do
    post1 = PostFactory.create
    post2 = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post2.id.to_s)
    end

    post1 = Post::BaseQuery.new.preload_comment.find(post1.id)
    post2 = Post::BaseQuery.new.preload_comment.find(post2.id)

    post1.comment.should eq(comment1)
    post1.comment.should_not eq(comment2)

    post2.comment.should eq(comment2)
    post2.comment.should_not eq(comment1)
  end

  it "returns nil when there is no child" do
    post = PostFactory.create

    post = Post::BaseQuery.new.preload_comment.find(post.id)

    post.comment.should be_nil
    post.comment_preloaded?.should be_true
    post.comment!.should be_nil
  end

  it "excludes other kinds with the same id and nil ids" do
    post = PostFactory.create

    valid = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    post = Post::BaseQuery.new.preload_comment.find(post.id)

    post.comment.should eq(valid)
    post.comment.should_not eq(wrong_kind)
    post.comment.should_not eq(nil_id)

    post.comment_query.results.map(&.id).should eq([valid.id])
    post.comment_query.results.map(&.id).should_not contain(wrong_kind.id)
    post.comment_query.results.map(&.id).should_not contain(nil_id.id)
  end

  it "queries and counts only the matching child" do
    post = PostFactory.create
    empty_post = PostFactory.create
    invalid_only_post = PostFactory.create

    valid = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(invalid_only_post.id.to_s)
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
    end

    post = Post::BaseQuery.new.find(post.id)
    empty_post = Post::BaseQuery.new.find(empty_post.id)
    invalid_only_post = Post::BaseQuery.new.find(invalid_only_post.id)

    post.comment_query.results.map(&.id).should eq([valid.id])
    post.comment_query.results.map(&.id).should_not contain(wrong_kind.id)
    post.comment_query.results.map(&.id).should_not contain(nil_id.id)

    post.comment_count.should eq(1_i64)
    empty_post.comment_count.should eq(0_i64)
    invalid_only_post.comment_count.should eq(0_i64)

    empty_post.comment_query.results.should be_empty
    invalid_only_post.comment_query.results.should be_empty
  end

  it "lazy loads the child with the bang method" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    post.comment_preloaded?.should be_false
    post.comment!.should eq(comment)
  end

  it "lazy loads when lazy loading is enabled" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    Avram.temp_config(lazy_load_enabled: true) do
      post.comment.should eq(comment)
    end
  end

  it "skips already-preloaded records unless forced" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    without_force = Post::BaseQuery.new
      .preload_comment(Comment::BaseQuery.new.none)
      .preload_comment
      .find(post.id)

    without_force.comment.should be_nil
    without_force.comment_preloaded?.should be_true

    with_force = Post::BaseQuery.new
      .preload_comment(Comment::BaseQuery.new.none)
      .preload_comment(force: true)
      .find(post.id)

    with_force.comment.should eq(comment)
    with_force.comment_preloaded?.should be_true
  end

  it "batch preloads the child for multiple owners" do
    post1 = PostFactory.create
    post2 = PostFactory.create
    post3 = PostFactory.create

    post1_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post1.id.to_s)
    end

    nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    post3_wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post3.id.to_s)
    end

    post3_nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    posts = Post::BaseQuery.new
      .id.in([post1.id, post2.id, post3.id])
      .preload_comment
      .results
      .index_by(&.id)

    posts[post1.id].comment.should eq(post1_comment)
    posts[post2.id].comment.should be_nil
    posts[post3.id].comment.should be_nil

    posts.each_value do |post|
      post.comment_preloaded?.should be_true
    end

    invalid_ids = [
      wrong_kind.id,
      nil_id.id,
      post3_wrong_kind.id,
      post3_nil_id.id,
    ]

    loaded_ids = posts.values.compact_map(&.comment).map(&.id)

    (loaded_ids & invalid_ids).should be_empty
  end

  it "preloads a single record with the query class" do
    post = PostFactory.create

    comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)
    preloaded = Post::BaseQuery.preload_comment(post)

    preloaded.comment.should eq(comment)
    preloaded.comment_preloaded?.should be_true
  end

  it "preloads multiple records with the query class" do
    post1 = PostFactory.create
    post2 = PostFactory.create
    post3 = PostFactory.create

    post1_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post1.id.to_s)
    end

    nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    post3_wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post3.id.to_s)
    end

    post3_nil_id = CommentFactory.create do |factory|
      factory.kind(:post)
    end

    posts = Post::BaseQuery.preload_comment([post1, post2, post3])
      .index_by(&.id)

    posts[post1.id].comment.should eq(post1_comment)
    posts[post2.id].comment.should be_nil
    posts[post3.id].comment.should be_nil

    posts.each_value do |post|
      post.comment_preloaded?.should be_true
    end

    invalid_ids = [
      wrong_kind.id,
      nil_id.id,
      post3_wrong_kind.id,
      post3_nil_id.id,
    ]

    loaded_ids = posts.values.compact_map(&.comment).map(&.id)

    (loaded_ids & invalid_ids).should be_empty
  end

  it "accepts a preload query block" do
    post = PostFactory.create

    special = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
      factory.body("Special")
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
      factory.body("Regular")
    end

    post = Post::BaseQuery.new.find(post.id)

    query_loaded = Post::BaseQuery.new
      .preload_comment(&.body("Special"))
      .find(post.id)

    query_loaded.comment.should eq(special)

    class_loaded = Post::BaseQuery.preload_comment(post) do |query|
      query.body("Special")
    end

    class_loaded.comment.should eq(special)
  end

  it "supports custom discriminator and id columns" do
    photo1 = PhotoFactory.create
    photo2 = PhotoFactory.create

    valid = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(photo1.id.to_s)
      factory.emoji("❤️")
    end

    wrong_kind = ReactionFactory.create do |factory|
      factory.subject_type(:post)
      factory.subject_id(photo1.id.to_s)
    end

    nil_id = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
    end

    photos = Photo::BaseQuery.new
      .id.in([photo1.id, photo2.id])
      .preload_reaction
      .results
      .index_by(&.id)

    photos[photo1.id].reaction.should eq(valid)
    photos[photo2.id].reaction.should be_nil

    photos.each_value do |photo|
      photo.reaction_preloaded?.should be_true
    end

    invalid_ids = [wrong_kind.id, nil_id.id]

    loaded_ids = photos.values.compact_map(&.reaction).map(&.id)

    (loaded_ids & invalid_ids).should be_empty

    photos[photo1.id].reaction!.should eq(valid)
    photos[photo2.id].reaction!.should be_nil

    photos[photo1.id].reaction_query.results.map(&.id).should eq([valid.id])
    photos[photo1.id].reaction_query.results.map(&.id)
      .should_not(contain wrong_kind.id)
    photos[photo1.id].reaction_query.results.map(&.id)
      .should_not(contain nil_id.id)
    photos[photo2.id].reaction_query.results.should be_empty

    photos[photo1.id].reaction_count.should eq(1_i64)
    photos[photo2.id].reaction_count.should eq(0_i64)

    block_loaded = Photo::BaseQuery.new
      .id.in([photo1.id])
      .preload_reaction(&.emoji("❤️"))
      .results
      .first

    block_loaded.reaction.should eq(valid)

    forced = Photo::BaseQuery.new
      .preload_reaction(Reaction::BaseQuery.new.none)
      .preload_reaction(force: true)
      .find(photo1.id)

    forced.reaction.should eq(valid)
  end

  it "exposes the preloaded state" do
    post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)
    post.comment_preloaded?.should be_false

    post = Post::BaseQuery.new.preload_comment.find(post.id)
    post.comment_preloaded?.should be_true
  end

  it "documents first-wins behavior for duplicate rows" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    # `polymorphic_has_one` assumes a UNIQUE index on the discriminator/id
    # pair. Without it, duplicates collapse silently and the first row wins.
    post = Post::BaseQuery.new.preload_comment.find(post.id)

    post.comment.should_not be_nil
    [comment1.id, comment2.id].should contain(post.comment.not_nil!.id)
    post.comment_count.should eq(2_i64)
  end

  it "generates the exact inner join statement for the comment association" do
    expected = <<-SQL
      SELECT "posts"."id", "posts"."title" FROM posts \
      INNER JOIN comments ON "posts"."id"::text = "comments"."kind_id" \
      AND "comments"."kind" = 'Post'
      SQL

    Post::BaseQuery.new.join_comment.query.statement.should eq(expected)
    Post::BaseQuery.new.inner_join_comment.query.statement.should eq(expected)
  end

  it "generates outer join clauses for the comment association" do
    on_sql = <<-SQL
      ON "posts"."id"::text = "comments"."kind_id" \
      AND "comments"."kind" = 'Post'
      SQL

    Post::BaseQuery.new.left_join_comment.query.statement
      .should contain("LEFT JOIN comments #{on_sql}")

    Post::BaseQuery.new.right_join_comment.query.statement
      .should contain("RIGHT JOIN comments #{on_sql}")

    Post::BaseQuery.new.full_join_comment.query.statement
      .should contain("FULL JOIN comments #{on_sql}")
  end

  it "merges a child query filter into the join" do
    special_post = PostFactory.create
    regular_post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(special_post.id.to_s)
      factory.body("Special")
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(regular_post.id.to_s)
      factory.body("Regular")
    end

    where_comment = Comment::BaseQuery.new.body("Special")
    query = Post::BaseQuery.new.join_comment(where_comment)

    join_sql = <<-SQL
      INNER JOIN comments ON "posts"."id"::text = "comments"."kind_id" \
      AND "comments"."kind" = 'Post'
      SQL

    query.query.statement.should contain(join_sql)
    query.query.statement.should contain("WHERE")
    query.query.statement.should contain(%("comments"."body" = $1))

    ids = [special_post.id, regular_post.id]

    Post::BaseQuery.new.id.in(ids)
      .join_comment(Comment::BaseQuery.new.body("Special"))
      .results
      .map(&.id)
      .should(eq [special_post.id])
  end

  it "does not mutate the original query when joining" do
    original = Post::BaseQuery.new
    statement = original.query.statement

    original.join_comment
    original.left_join_comment

    original.query.statement.should eq(statement)
    original.query.statement.should_not contain("JOIN")
  end

  it "returns only owners with a matching child on inner joins" do
    matching_post = PostFactory.create
    empty_post = PostFactory.create
    wrong_kind_post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(matching_post.id.to_s)
    end

    # Same id as the owner, but the discriminator does not match.
    CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(wrong_kind_post.id.to_s)
    end

    ids = [matching_post.id, empty_post.id, wrong_kind_post.id]

    Post::BaseQuery.new.id.in(ids)
      .join_comment.results
      .map(&.id)
      .should(eq [matching_post.id])

    Post::BaseQuery.new.id.in(ids)
      .inner_join_comment.results
      .map(&.id)
      .should(eq [matching_post.id])
  end

  it "retains owners without a child on left joins" do
    matching_post = PostFactory.create
    empty_post = PostFactory.create
    wrong_kind_post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(matching_post.id.to_s)
    end

    # Same id as the owner, but the discriminator does not match. The
    # discriminator lives in `ON`, so a LEFT JOIN keeps the owner.
    CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(wrong_kind_post.id.to_s)
    end

    ids = [matching_post.id, empty_post.id, wrong_kind_post.id]

    result_ids = Post::BaseQuery.new.id.in(ids)
      .left_join_comment.results
      .map(&.id)

    result_ids.size.should eq(3)
    result_ids.should contain(matching_post.id)
    result_ids.should contain(empty_post.id)
    result_ids.should contain(wrong_kind_post.id)
  end

  it "returns only photos with matching reactions on joins" do
    matching_photo = PhotoFactory.create
    wrong_kind_photo = PhotoFactory.create
    empty_photo = PhotoFactory.create

    ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(matching_photo.id.to_s)
    end

    # Same id as a photo, but the discriminator does not match.
    ReactionFactory.create do |factory|
      factory.subject_type(:post)
      factory.subject_id(wrong_kind_photo.id.to_s)
    end

    join_sql = <<-SQL
      INNER JOIN reactions ON "photos"."id"::text = \
      "reactions"."subject_id" AND "reactions"."subject_type" = 'Photo'
      SQL

    Photo::BaseQuery.new.join_reaction.query.statement.should contain(join_sql)

    ids = [matching_photo.id, wrong_kind_photo.id, empty_photo.id]

    Photo::BaseQuery.new.id.in(ids)
      .join_reaction.results
      .map(&.id)
      .should(eq [matching_photo.id])

    Photo::BaseQuery.new.id.in(ids)
      .inner_join_reaction.results
      .map(&.id)
      .should(eq [matching_photo.id])

    left_ids = Photo::BaseQuery.new.id.in(ids)
      .left_join_reaction.results
      .map(&.id)

    left_ids.size.should eq(3)
    left_ids.should contain(matching_photo.id)
    left_ids.should contain(wrong_kind_photo.id)
    left_ids.should contain(empty_photo.id)
  end
end
