class PhotoFactory < Avram::Factory
  def initialize
    set_defaults
  end

  private def set_defaults
    caption "Photo"
  end
end
