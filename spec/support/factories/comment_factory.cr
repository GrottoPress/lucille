class CommentFactory < Avram::Factory
  def initialize
    set_defaults
  end

  private def set_defaults
    kind :post
    body "Comment"
  end
end
