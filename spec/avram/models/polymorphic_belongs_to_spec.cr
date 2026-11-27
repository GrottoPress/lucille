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

    photo_comment = CommentFactory.create do |factory|
      factory.kind(:photo)
      factory.kind_id(post.id.to_s)
    end

    Comment::BaseQuery.new.post_id(post.id).results.should eq([post_comment])
    Comment::BaseQuery.new.photo_id(photo.id).results.should be_empty
    Comment::BaseQuery.new.post_id([post.id]).results.should eq([post_comment])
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
      .preload_post { |query| query.id(post.id) }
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
end
