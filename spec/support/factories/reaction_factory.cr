class ReactionFactory < Avram::Factory
  def initialize
    set_defaults
  end

  private def set_defaults
    subject_type :post
    emoji "👍"
  end
end
