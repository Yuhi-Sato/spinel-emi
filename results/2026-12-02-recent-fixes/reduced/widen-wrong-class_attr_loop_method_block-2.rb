class Core
  ATTR_READER_NAMES = %i(
  ).each(&method(:attr_reader))
  def initialize
  end
end
p Core.public_method_defined?(:completion_append_character), Core.public_method_defined?(:completion_proc=)
