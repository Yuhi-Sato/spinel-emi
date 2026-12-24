# Tell which of the causes upstream asked to hold back a reduced case belongs to, so that only the rest is filed.
#
# ruby tools/cause.rb [--output FILE] CASE...
#
# CASE is a Ruby program, or a case directory (its min.rb, else its mutant.rb). FILE is what Spinel printed for it; for a
# case directory it is err.txt and got.txt when they exist. Prints one line per case: `hold` or `file`, the numbers of
# the causes, the case, and the code that matched each cause.
#
# On 2026-12-25 upstream asked to hold back new reports of six causes until the work on them is on master
# (https://github.com/matz/spinel/issues/19297#issuecomment-8038255609):
#
#   1 block     a literal block on a call that never runs it (`{ |*| break 9 }`, `{ }`)
#   2 send      send, __send__ or public_send of a name known only at run time
#   3 method    a Method object: x.method(:m).call, super_method, parameters, ...
#   4 later     a declaration that comes later, may not run, or stands in dead code (def, alias, include, private, ...)
#   5 class     a class held in a value: id(Struct).new, k = Fiber or nil
#   6 element   an Array or a Hash whose element type has to widen
#
# It reads the program, not the reason of the bug: a case may use one of these and fail for another reason. So `hold`
# means "look before filing", and `file` means that none of the six was seen.
require 'prism'

module EMI
  class Cause < Prism::Visitor
    NAMES = { 1 => 'block', 2 => 'send', 3 => 'method', 4 => 'later', 5 => 'class', 6 => 'element' }.freeze
    SENDS = %i[send __send__ public_send].freeze
    METHOD_OBJECTS = %i[method public_method singleton_method instance_method public_instance_method super_method unbind].freeze
    DECLARATIONS = %i[include extend prepend private protected public module_function private_class_method
                      public_class_method private_constant attr_reader attr_writer attr_accessor attr define_method
                      define_singleton_method alias_method remove_method undef_method refine using].freeze
    # built-in calls that run their block
    RUNS_BLOCK = (Enumerable.instance_methods - %i[first to_a entries to_set include? member? lazy] +
                  %i[each times tap loop open new proc lambda catch upto downto step call yield each_index each_pair each_key
                     each_value each_char each_byte each_line each_grapheme_cluster each_codepoint map! collect! select!
                     filter! reject! keep_if delete_if delete sort! sort_by! uniq! fill fetch index rindex find_index bsearch
                     bsearch_index combination permutation repeated_combination repeated_permutation product cycle dig
                     transform_values transform_values! transform_keys transform_keys! merge merge! update any? all? none?
                     one? count sum fetch_values default_proc gsub gsub! sub sub! scan upto match match? tr
                     instance_eval instance_exec class_eval class_exec module_eval module_exec then yield_self
                     synchronize fork at_exit trap popen pipe define_method define_singleton_method enum_for to_enum
                     to_proc produce resume transfer]).to_h { |m| [m, true] }.freeze
    # calls that take a class and do not keep it
    TAKES_CLASS = %i[is_a? kind_of? instance_of? raise fail include extend prepend === == != equal? eql? < <= > >= <=> !
                     include? p puts print inspect to_s assert_raises].freeze
    # the classes and modules of this Ruby, without the warning that reading a deprecated constant gives
    CLASSES = begin
      verbose, $VERBOSE = $VERBOSE, nil
      Object.constants.select { |c| Object.const_get(c).is_a?(Module) }.to_h { |c| [c, true] }.freeze
    ensure
      $VERBOSE = verbose
    end
    ELEMENT = /cannot store .+ (?:into an? |as a (?:key|value)|key )|reached a slot typed as|hash was not widened|typed array holds one kind/

    # {cause number => the code that matched first}
    def self.of(source, output = '')
      result = Prism.parse(source)
      visitor = new
      visitor.collect(result.value)
      result.value.accept(visitor)
      found = visitor.found
      if (line = output.to_s.scrub.lines.grep(ELEMENT).first)
        found[6] ||= line.strip
      end
      found.sort.to_h
    end

    attr_reader :found

    def initialize
      super
      @found = {}
      @conditional = 0
      @classes = {}
      @opened = {}
      @used = {}
      @defined = {}
      @ran = false
    end

    # The names of the program's own classes and the methods it defines, before the walk.
    def collect(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode then @classes[node.name] = true
      when Prism::DefNode then @defined[node.name] = true
      when Prism::ConstantWriteNode
        value = node.value
        @classes[node.name] = true if value.is_a?(Prism::CallNode) && %i[new define].include?(value.name) &&
                                      value.receiver.is_a?(Prism::ConstantReadNode) &&
                                      %i[Struct Class Module Data].include?(value.receiver.name)
      end
      node.compact_child_nodes.each { |child| collect(child) }
    end

    def visit_program_node(node)
      node.statements.body.each do |statement|
        statement.accept(self)
        @ran = true unless declaration?(statement)
      end
    end

    def visit_class_node(node)
      opened(node, node.constant_path.slice)
      visit_child_nodes(node)
    end

    def visit_module_node(node)
      opened(node, node.constant_path.slice)
      visit_child_nodes(node)
    end

    def visit_singleton_class_node(node)
      seen(4, node) if @conditional.positive?
      visit_child_nodes(node)
    end

    def visit_def_node(node)
      seen(4, node) if @conditional.positive? || @used[node.name]
      # what a method body declares is declared when it is called
      conditionally { visit_child_nodes(node) }
    end

    def visit_alias_method_node(node)
      seen(4, node) if @conditional.positive? || (node.new_name.is_a?(Prism::SymbolNode) && @used[node.new_name.unescaped.to_sym])
    end

    def visit_undef_node(node) = seen(4, node)

    %i[if unless while until begin case case_match and or rescue_modifier lambda].each do |kind|
      define_method(:"visit_#{kind}_node") { |node| conditionally { visit_child_nodes(node) } }
    end

    def visit_call_node(node)
      name = node.name
      block = node.block
      first = node.arguments&.arguments&.first
      @used[name] = true
      seen(1, node) if block.is_a?(Prism::BlockNode) && unused?(block, name)
      seen(2, node) if SENDS.include?(name) && first && !literal_name?(first)
      seen(3, node) if METHOD_OBJECTS.include?(name) && (first || %i[super_method unbind].include?(name))
      if DECLARATIONS.include?(name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && @conditional.positive?
        seen(4, node)
      end
      node.arguments&.arguments&.each { |arg| held(arg) } unless TAKES_CLASS.include?(name) || class_call?(node)
      node.receiver&.accept(self)
      node.arguments&.accept(self)
      case block
      when Prism::BlockNode then conditionally(unless_class_body: class_body_block?(node)) { visit_child_nodes(block) }
      else block&.accept(self)
      end
    end

    # A name given as a Symbol is a use too: respond_to?(:shout) before the def of shout.
    def visit_symbol_node(node) = (@used[node.unescaped.to_sym] = true)

    def visit_array_node(node)
      node.elements.each { |element| held(element) }
      visit_child_nodes(node)
    end

    def visit_assoc_node(node)
      held(node.value)
      visit_child_nodes(node)
    end

    # C = SomeClass gives the class another name; a constant set where it may not run is a late declaration.
    %i[constant constant_path].each do |kind|
      define_method(:"visit_#{kind}_write_node") do |node|
        seen(4, node) if @conditional.positive?
        held(node.value)
        visit_child_nodes(node)
      end
    end

    %i[local_variable instance_variable global_variable class_variable].each do |kind|
      %w[write or_write and_write].each do |write|
        define_method(:"visit_#{kind}_#{write}_node") do |node|
          held(node.value)
          visit_child_nodes(node)
        end
      end
    end

    private

    def seen(cause, node) = @found[cause] ||= node.slice.lines.first.strip[0, 80]

    def conditionally(unless_class_body: false)
      return yield if unless_class_body

      @conditional += 1
      yield
    ensure
      @conditional -= 1 unless unless_class_body
    end

    # A class body: a second one, or one of a built-in class after the program has run something, is a later declaration.
    def opened(node, path)
      seen(4, node) if @conditional.positive? || (@ran && (@opened[path] || CLASSES[path.delete_prefix('::').to_sym]))
      @opened[path] = true
    end

    def declaration?(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode, Prism::DefNode, Prism::AliasMethodNode, Prism::ConstantWriteNode then true
      when Prism::CallNode then node.receiver.nil? && (DECLARATIONS.include?(node.name) || node.name == :require)
      else false
      end
    end

    def literal_name?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # `{ }`, `{ |*| break 9 }` and `{ |v| v }` on a call that does not run it, as ignored_block.rb writes them. A method the
    # program defines may run its block: only the shapes nobody writes by hand count there.
    def unused?(block, name)
      quiet = !RUNS_BLOCK[name] && !@defined[name]
      return quiet if block.body.nil?

      body = block.body.is_a?(Prism::StatementsNode) && block.body.body.size == 1 ? block.body.body.first : nil
      return true if body.is_a?(Prism::BreakNode) && block.parameters&.slice == '|*|'

      body.is_a?(Prism::LocalVariableReadNode) && (body.name == :emi_b || (quiet && body.slice == block.parameters&.parameters&.slice))
    end

    def class_name?(node)
      return CLASSES[node.name] || @classes[node.name] if node.is_a?(Prism::ConstantReadNode)

      node.is_a?(Prism::ConstantPathNode) && (CLASSES[node.name] || @classes[node.name])
    end

    # A class that a value now holds.
    def held(node) = (seen(5, node) if class_name?(node))

    # Class.new(Parent), Struct.new(..., Parent): the class is made from it, not held
    def class_call?(node)
      node.name == :new && node.receiver.is_a?(Prism::ConstantReadNode) && %i[Class Struct Module].include?(node.receiver.name)
    end

    def class_body_block?(node)
      class_call?(node) || (node.name == :define && node.receiver.is_a?(Prism::ConstantReadNode) && node.receiver.name == :Data)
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
    found = EMI::Cause.of(File.read(file), said)
    puts [found.empty? ? 'file' : 'hold', found.keys.join(','), path, *found.map { |n, code| "#{EMI::Cause::NAMES[n]}: #{code}" }].join("\t")
  end
end
