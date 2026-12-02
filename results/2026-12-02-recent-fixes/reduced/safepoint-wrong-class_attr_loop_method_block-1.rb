class Core
  ATTR_READER_NAMES = (Object.new; %i(
  )).each(&method(:attr_reader))
  ("emi".dup; %i(prompt_proc output_modifier_proc)).each(&method(:attr_accessor))
end
p (Object.new; Core.public_method_defined?(:completion_append_character)), ("emi".dup; Core.public_method_defined?(:completion_proc=))
