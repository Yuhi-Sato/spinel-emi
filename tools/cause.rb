# Tell which of the forms upstream knows it does not support a reduced case uses, so that only the rest is filed.
#
# ruby tools/cause.rb [--output FILE] CASE...
#
# CASE is a Ruby program, or a case directory (its min.rb, else its mutant.rb). FILE is what Spinel printed for it; for a
# case directory it is err.txt and got.txt when they exist. Prints one line per case: `hold` or `file`, the numbers of
# the forms, the case, and the code that matched each form.
#
# On 2026-12-28 upstream said that the six causes held back since 2026-12-25 are mended, and named the forms it knows are
# still not supported (https://github.com/matz/spinel/issues/19297#issuecomment-8135799624):
#
#   1 send        send of a name known only at run time on Math or File
#   2 parameters  parameters of a builtin's Method object, and Kernel.method(:format)
#   3 undef       undef_method in a block
#   4 define      define_method on a value of any class, and alias_method with a name known only at run time
#   5 condition   a builtin module mixed in, or a def of a name another method answers, where only the run decides
#
# A refusal (at compile time, or a NotImplementedError at run time) of one of these is not to be reported: `hold`. A
# silent wrong answer or C that does not compile is, also in these forms: `file`. It reads the program, not the reason of
# the bug, so look at a `hold` case whose refusal names something else.
require 'prism'

module EMI
  class Cause < Prism::Visitor
    NAMES = { 1 => 'send', 2 => 'parameters', 3 => 'undef', 4 => 'define', 5 => 'condition' }.freeze
    SENDS = %i[send __send__ public_send].freeze
    DECLARES = %i[include extend prepend attr_reader attr_writer attr_accessor].freeze
    REFUSED = /NotImplementedError|^spinel: \S+\.rb:\d+: (?!warning)/

    # Did Spinel refuse the program, rather than answer wrong or make C that does not compile?
    def self.refused?(output) = output.to_s.scrub.match?(REFUSED) && !output.to_s.scrub.include?('C compilation failed')

    # {form number => the code that matched first}
    def self.of(source)
      visitor = new
      Prism.parse(source).value.accept(visitor)
      visitor.found.sort.to_h
    end

    attr_reader :found

    def initialize
      super
      @found = {}
      @conditional = 0
      @block = 0
    end

    def visit_def_node(node)
      seen(5, node) if @conditional.positive?
      conditionally { visit_child_nodes(node) }
    end

    %i[if unless while until begin case case_match and or rescue_modifier lambda].each do |kind|
      define_method(:"visit_#{kind}_node") { |node| conditionally { visit_child_nodes(node) } }
    end

    def visit_call_node(node)
      name = node.name
      first = node.arguments&.arguments&.first
      on = node.receiver&.slice
      seen(1, node) if SENDS.include?(name) && first && !literal?(first) && %w[Math File ::Math ::File].include?(on)
      seen(2, node) if name == :parameters || (name == :method && on == 'Kernel')
      seen(3, node) if name == :undef_method && @block.positive?
      seen(4, node) if name == :define_method && (@block.positive? || (on && on != 'self'))
      seen(4, node) if name == :alias_method && node.arguments&.arguments&.any? { |arg| !literal?(arg) }
      seen(5, node) if DECLARES.include?(name) && @conditional.positive?
      node.receiver&.accept(self)
      node.arguments&.accept(self)
      return node.block&.accept(self) unless node.block.is_a?(Prism::BlockNode)

      @block += 1
      class_body?(node) ? visit_child_nodes(node.block) : conditionally { visit_child_nodes(node.block) }
      @block -= 1
    end

    private

    def seen(form, node) = @found[form] ||= node.slice.lines.first.strip[0, 80]

    def conditionally
      @conditional += 1
      yield
      @conditional -= 1
    end

    def literal?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # Class.new { }, Module.new { }, Struct.new { } and Data.define { }: a body that runs
    def class_body?(node)
      on = node.receiver&.slice
      (node.name == :new && %w[Class Module Struct].include?(on)) || (node.name == :define && on == 'Data')
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Encoding.default_external = 'UTF-8'
  args = ARGV.dup
  output = nil
  if (at = args.index('--output'))
    abort 'usage: ruby tools/cause.rb [--output FILE] CASE...' unless args[at + 1]
    output = File.read(args[at + 1])
    args.slice!(at, 2)
  end
  abort 'usage: ruby tools/cause.rb [--output FILE] CASE...' if args.empty?
  args.each do |path|
    file, said = path, output
    if File.directory?(path)
      file = %w[min.rb mutant.rb].map { |f| File.join(path, f) }.find { |f| File.exist?(f) } or abort "no program in #{path}"
      said ||= %w[err.txt got.txt].map { |f| File.join(path, f) }.select { |f| File.exist?(f) }.map { |f| File.read(f) }.join
    end
    found = EMI::Cause.of(File.read(file))
    hold = found.any? && EMI::Cause.refused?(said)
    puts [hold ? 'hold' : 'file', found.keys.join(','), path, *found.map { |n, code| "#{EMI::Cause::NAMES[n]}: #{code}" }].join("\t")
  end
end
