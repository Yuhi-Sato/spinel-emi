# EMI by another access: reach a constant, an instance variable or a method of self by another spelling of the same name.
#
# Spinel resolves these names when it compiles, and has one path for each spelling:
#
#   const   `C`          ->  `::C`, `Object::C`, `Object.const_get(:C)`; `M::C` -> `M.const_get(:C)`, `(M)::C`
#   define  `C = v`      ->  `Object::C = v`, `C ||= v`, `C, _ = [v, 0]`, and `C = (v)` in a `1.times` through const_set
#   ivar    `@x`         ->  `instance_variable_get(:@x)`, `instance_eval { @x }`, `instance_exec(0) { |emi_z| @x }`
#   write   `@x = v`     ->  `instance_variable_set(:@x, (v))`, `(@x, _ = (v), 0; @x)`; `@x += v` -> `@x = @x + (v)`;
#                            `@x ||= v` -> `(@x || (@x = (v)))`
#   self    `m(a)`       ->  `self.m(a)`
#   safe    `x.m(a)`     ->  `x&.m(a)`, `x::m(a)`
#
# `const` and `define` take constants that the program defines at its top level. A name read out of a class held in a
# value (`self.class::C`) is left out: Spinel refuses most uses of it. Sites are on lines that CRuby's line coverage says
# ran.
#
# ruby mutators/access.rb --limit 200 --mutants 3 [--mode mix|const|define|ivar|write|self|safe] [--jobs 4] [--seed 1]
#   [--out out/access]
require_relative '../lib/harness'

MODES = %w[const define ivar write self safe].freeze
# Calls on self that print, declare, or read the frame or the block they stand in.
SKIP = %i[p pp puts print printf putc format sprintf raise loop catch throw exit abort warn sleep rand srand proc lambda
          block_given? binding local_variables __method__ require require_relative load using refine at_exit include
          extend prepend define_method alias_method undef_method remove_method attr attr_reader attr_writer
          attr_accessor private public protected module_function private_constant public_constant private_class_method
          public_class_method].freeze

class AccessSites < Prism::Visitor
  attr_reader :sites

  def initialize(cov, top)
    @cov = cov
    @top = top # names of the constants the program defines at its top level
    @depth = 0
    @sites = Hash.new { |h, k| h[k] = [] } # mode => [[node, new text], ...]
    super()
  end

  def visit_class_node(n)
    n.superclass&.accept(self)
    within { n.body&.accept(self) }
  end

  def visit_module_node(n) = within { n.body&.accept(self) }
  def visit_singleton_class_node(n) = within { super }
  def visit_def_node(n) = within { super }

  def visit_constant_read_node(n)
    c = n.name
    add(:const, n, "::#{c}", "Object::#{c}", "Object.const_get(:#{c})") if @top.include?(c)
  end

  def visit_constant_path_node(n)
    add(:const, n, "#{n.parent.slice}.const_get(:#{n.name})", "(#{n.parent.slice})::#{n.name}") if n.parent
    super
  end

  # In the program itself, not in a class body, where `Object::C` is another constant.
  def visit_constant_write_node(n)
    c, v = n.name, n.value.slice
    if @depth.zero? && @top.include?(c)
      add(:define, n, "Object::#{c} = #{v}", "#{c} ||= #{v}", "#{c}, _ = [(#{v}), 0]",
          "1.times { Object.const_set(:#{c}, (#{v})) }")
    end
    super
  end

  def visit_instance_variable_read_node(n)
    x = n.name
    add(:ivar, n, "instance_variable_get(:#{x})", "instance_eval { #{x} }", "instance_exec(0) { |emi_z| #{x} }")
  end

  def visit_instance_variable_write_node(n)
    x, v = n.name, n.value.slice
    add(:write, n, "instance_variable_set(:#{x}, (#{v}))", "(#{x}, _ = (#{v}), 0; #{x})")
    super
  end

  def visit_instance_variable_operator_write_node(n)
    add(:write, n, "#{n.name} = #{n.name} #{n.binary_operator} (#{n.value.slice})")
    super
  end

  def visit_instance_variable_or_write_node(n)
    add(:write, n, "(#{n.name} || (#{n.name} = (#{n.value.slice})))")
    super
  end

  def visit_call_node(n)
    text = n.slice
    if n.receiver.nil?
      add(:self, n, "self.#{text}") if n.name.match?(/\A[a-z_]\w*[?!]?\z/) && !SKIP.include?(n.name)
    elsif n.call_operator == '.' && n.message_loc && n.name.match?(/\A[a-z_]\w*[?!]?\z/)
      at = n.call_operator_loc.start_offset - n.location.start_offset
      before, after = text.byteslice(0, at), text.byteslice(at + 1..)
      add(:safe, n, "#{before}&.#{after}", "#{before}::#{after}")
    end
    super
  end

  private

  def within
    @depth += 1
    yield
    @depth -= 1
  end

  def add(mode, node, *texts)
    return if node.slice.include?('<<~') || node.slice.include?('<<-') # a heredoc's body would stay behind
    return unless @cov[node.location.start_line].to_i.positive?
    texts.each { |t| @sites[mode.to_s] << [node, t] }
  end
end

# The constants written, or opened as a class or module, by the statements of the program itself.
def top_constants(program)
  program.statements.body.filter_map do |n|
    case n
    when Prism::ConstantWriteNode then n.name
    when Prism::ClassNode, Prism::ModuleNode then n.constant_path.name if n.constant_path.is_a?(Prism::ConstantReadNode)
    end
  end
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = AccessSites.new(cov, top_constants(res.value))
  res.value.accept(v)
  mode = (opt[:mode] == 'mix' ? MODES : [opt[:mode]]).select { |m| v.sites.key?(m) }.sample(random: rng)
  return nil unless mode
  node, text = v.sites[mode].sample(random: rng)
  m = EMI.splice(src, [[node.location.start_offset, node.location.length, text]])
  return nil unless Prism.parse(m).success?
  [m, ["#{mode} line #{node.location.start_line}: #{node.slice.lines.first.strip[0, 60]} -> #{text.lines.first.strip[0, 80]}"]]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "access-#{opt[:mode]}")
  EMI.drive(opt, 'access') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
