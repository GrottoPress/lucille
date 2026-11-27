class PostFactory < Avram::Factory
  def initialize
    set_defaults
  end

  private def set_defaults
    title "Post"
  end
end
