require "../../spec_helper"

describe Lucille::PolymorphicHasMany do
  it "raises when the association is not preloaded" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    expect_raises(Avram::LazyLoadError) do
      post.comments
    end

    post.comments!.map(&.id).sort!.should eq([comment1.id, comment2.id].sort)
  end

  it "returns all children for the owner" do
    post = PostFactory.create
    other_post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(other_post.id.to_s)
    end

    post = Post::BaseQuery.new.preload_comments.find(post.id)

    post.comments.map(&.id).sort!.should eq([comment1.id, comment2.id].sort)
  end

  it "returns an empty array when there are no children" do
    post = PostFactory.create

    post = Post::BaseQuery.new.preload_comments.find(post.id)

    post.comments.should be_empty
    post.comments_preloaded?.should be_true
    post.comments!.should be_empty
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

    post = Post::BaseQuery.new.preload_comments.find(post.id)

    post.comments.map(&.id).should eq([valid.id])
    post.comments.map(&.id).should_not contain(wrong_kind.id)
    post.comments.map(&.id).should_not contain(nil_id.id)

    post.comments_query.results.map(&.id).should eq([valid.id])
    post.comments_query.results.map(&.id).should_not contain(wrong_kind.id)
    post.comments_query.results.map(&.id).should_not contain(nil_id.id)
  end

  it "queries only the matching children" do
    post = PostFactory.create
    other_post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
      factory.body("First")
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
      factory.body("Second")
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(other_post.id.to_s)
    end

    wrong_kind = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    results = post.comments_query.body.in(["First", "Second"]).results

    results.map(&.id).sort!.should eq([comment1.id, comment2.id].sort)
    results.map(&.id).should_not contain(wrong_kind.id)
  end

  it "counts only the matching children" do
    post = PostFactory.create
    empty_post = PostFactory.create
    invalid_only_post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    CommentFactory.create do |factory|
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

    post.comments_count.should eq(2_i64)
    empty_post.comments_count.should eq(0_i64)
    invalid_only_post.comments_count.should eq(0_i64)
  end

  it "lazy loads the children with the bang method" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    post.comments_preloaded?.should be_false
    post.comments!.map(&.id).sort!.should eq([comment1.id, comment2.id].sort)
  end

  it "lazy loads when lazy loading is enabled" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)

    Avram.temp_config(lazy_load_enabled: true) do
      post.comments.map(&.id).sort!.should eq([comment1.id, comment2.id].sort)
    end
  end

  it "skips already-preloaded records unless forced" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    without_force = Post::BaseQuery.new
      .preload_comments(Comment::BaseQuery.new.none)
      .preload_comments
      .find(post.id)

    without_force.comments.should be_empty

    with_force = Post::BaseQuery.new
      .preload_comments(Comment::BaseQuery.new.none)
      .preload_comments(force: true)
      .find(post.id)

    with_force.comments
      .map(&.id)
      .sort!
      .should(eq [comment1.id, comment2.id].sort)
  end

  it "batch preloads the children for multiple owners" do
    post1 = PostFactory.create
    post2 = PostFactory.create
    post3 = PostFactory.create

    post1_comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    post1_comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    post2_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post2.id.to_s)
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
      .preload_comments
      .results
      .index_by(&.id)

    posts[post1.id].comments
      .map(&.id)
      .sort!
      .should(eq [post1_comment1.id, post1_comment2.id].sort)

    posts[post2.id].comments.map(&.id).should eq([post2_comment.id])
    posts[post3.id].comments.should be_empty

    posts.each_value do |post|
      post.comments_preloaded?.should be_true
    end

    invalid_ids = [
      wrong_kind.id,
      nil_id.id,
      post3_wrong_kind.id,
      post3_nil_id.id
    ]

    posts.each_value do |post|
      (post.comments.map(&.id) & invalid_ids).should be_empty
    end
  end

  it "preloads a single record with the query class" do
    post = PostFactory.create

    comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)
    preloaded = Post::BaseQuery.preload_comments(post)

    preloaded.comments
      .map(&.id)
      .sort!
      .should(eq [comment1.id, comment2.id].sort)

    preloaded.comments_preloaded?.should be_true
  end

  it "preloads multiple records with the query class" do
    post1 = PostFactory.create
    post2 = PostFactory.create
    post3 = PostFactory.create

    post1_comment1 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    post1_comment2 = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post1.id.to_s)
    end

    post2_comment = CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post2.id.to_s)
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

    posts = Post::BaseQuery.preload_comments([post1, post2, post3])
      .index_by(&.id)

    posts[post1.id].comments
      .map(&.id)
      .sort!
      .should(eq [post1_comment1.id, post1_comment2.id].sort)

    posts[post2.id].comments.map(&.id).should eq([post2_comment.id])
    posts[post3.id].comments.should be_empty

    posts.each_value do |post|
      post.comments_preloaded?.should be_true
    end

    invalid_ids = [
      wrong_kind.id,
      nil_id.id,
      post3_wrong_kind.id,
      post3_nil_id.id
    ]

    posts.each_value do |post|
      (post.comments.map(&.id) & invalid_ids).should be_empty
    end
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
      .preload_comments(&.body("Special"))
      .find(post.id)

    query_loaded.comments.map(&.id).should eq([special.id])

    class_loaded = Post::BaseQuery.preload_comments(post) do |query|
      query.body("Special")
    end

    class_loaded.comments.map(&.id).should eq([special.id])
  end

  it "supports custom discriminator and id columns" do
    photo1 = PhotoFactory.create
    photo2 = PhotoFactory.create

    photo1_reaction1 = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(photo1.id.to_s)
    end

    photo1_reaction2 = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(photo1.id.to_s)
      factory.emoji("❤️")
    end

    photo2_reaction = ReactionFactory.create do |factory|
      factory.subject_type(:photo)
      factory.subject_id(photo2.id.to_s)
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
      .preload_reactions
      .results
      .index_by(&.id)

    photos[photo1.id].reactions
      .map(&.id)
      .sort!
      .should(eq [photo1_reaction1.id, photo1_reaction2.id].sort)

    photos[photo2.id].reactions.map(&.id).should eq([photo2_reaction.id])

    photos.each_value do |photo|
      photo.reactions_preloaded?.should be_true
    end

    invalid_ids = [wrong_kind.id, nil_id.id]

    photos.each_value do |photo|
      (photo.reactions.map(&.id) & invalid_ids).should be_empty
    end

    photos[photo1.id].reactions!
      .map(&.id)
      .sort!
      .should(eq [photo1_reaction1.id, photo1_reaction2.id].sort)

    photos[photo2.id].reactions!.map(&.id).should eq([photo2_reaction.id])

    photos[photo1.id].reactions_query
      .results.map(&.id)
      .sort!
      .should(eq [photo1_reaction1.id, photo1_reaction2.id].sort)

    photos[photo1.id].reactions_query
      .results
      .map(&.id)
      .should_not(contain wrong_kind.id)

    photos[photo1.id].reactions_query
      .results.map(&.id)
      .should_not(contain nil_id.id)

    photos[photo1.id].reactions_count.should eq(2_i64)
    photos[photo2.id].reactions_count.should eq(1_i64)

    block_loaded = Photo::BaseQuery.new
      .id.in([photo1.id])
      .preload_reactions(&.emoji("❤️"))
      .results
      .first

    block_loaded.reactions.map(&.id).should eq([photo1_reaction2.id])

    forced = Photo::BaseQuery.new
      .preload_reactions(Reaction::BaseQuery.new.none)
      .preload_reactions(force: true)
      .find(photo1.id)

    forced.reactions
      .map(&.id)
      .sort!
      .should(eq [photo1_reaction1.id, photo1_reaction2.id].sort)
  end

  it "exposes the preloaded state" do
    post = PostFactory.create

    CommentFactory.create do |factory|
      factory.kind(:post)
      factory.kind_id(post.id.to_s)
    end

    post = Post::BaseQuery.new.find(post.id)
    post.comments_preloaded?.should be_false

    post = Post::BaseQuery.new.preload_comments.find(post.id)
    post.comments_preloaded?.should be_true
  end
end
