# Metamorphic testing by reordering definitions: swap two adjacent definitions of one body (top level, class or
# module body). CRuby checks that the output is unchanged; then Spinel's must be too.
#
# Spinel decides at compile time when a definition takes effect (its load model: a method a later reopening defines,
# a mixin, an attribute, a constant). Moving a definition past another one, where CRuby answers the same, exercises
# that ordering logic directly; EMI's insertions and deletions do not.
#
# Movable statements: `def`, `class`, `module`, `attr_*`, `alias` / `alias_method`, `include` / `prepend` / `extend`,
# visibility words with arguments, `private def ...`, and constant writes of literals. A swap needs both statements to be
# movable and adjacent (nothing that runs code between them).
#
# --mode split instead cuts a class or module body in two at a statement boundary (`end; class Name`), turning the
# rest of the body into a reopening; --mode mix (default) picks swap or split per mutant.
#
# ruby mutators/reorder.rb --limit 300 --mutants 4 [--mode swap|split|mix] [--edits 2] [--jobs 4] [--seed 1] [--out out/reorder]
require_relative '../lib/harness'

DEF_CALLS = %w[attr_reader attr_writer attr_accessor attr alias_method include prepend extend private public protected
               module_function private_constant private_class_method public_class_method].freeze

def movable?(n)
  case n
  when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::AliasMethodNode then true
  when Prism::ConstantWriteNode
    n.value.is_a?(Prism::IntegerNode) || n.value.is_a?(Prism::StringNode) || n.value.is_a?(Prism::SymbolNode) ||
      n.value.is_a?(Prism::FloatNode) || n.value.is_a?(Prism::NilNode) || n.value.is_a?(Prism::TrueNode) ||
      n.value.is_a?(Prism::FalseNode)
  when Prism::CallNode
    n.receiver.nil? && DEF_CALLS.include?(n.name.to_s) && n.arguments && n.block.nil?
  else false
  end
end

class Bodies < Prism::Visitor
  attr_reader :pairs, :splits

  def initialize
    @pairs = [] # [node_a, node_b]
    @splits = [] # [class_node, offset of a statement to start a reopening at]
    super
  end

  # A class / module body can be cut in two at a statement boundary: `end; class Name` reopens it there.
  def split_points(n)
    body = n.body
    return unless body.is_a?(Prism::StatementsNode) && body.body.size >= 2
    return unless n.constant_path.is_a?(Prism::ConstantReadNode) || n.constant_path.is_a?(Prism::ConstantPathNode)
    body.body.each_cons(2) do |a, b|
      next if a.location.end_line == b.location.start_line
      @splits << [n, b.location.start_offset, b.location.start_line]
    end
  end

  def visit_class_node(n)
    split_points(n)
    super
  end

  def visit_module_node(n)
    split_points(n)
    super
  end

  def visit_statements_node(n)
    n.body.each_cons(2) do |a, b|
      next unless movable?(a) && movable?(b)
      next if a.location.start_line == b.location.start_line # `class A; end; class B; end` on one line: keep simple
      @pairs << [a, b]
    end
    super
  end
end

def mutate(src, rng, opt)
  res = Prism.parse(src)
  return nil unless res.success?
  v = Bodies.new
  res.value.accept(v)
  mode = opt[:mode] == 'mix' ? %w[swap split].sample(random: rng) : opt[:mode]
  mode = 'swap' if mode == 'split' && v.splits.empty?
  mode = 'split' if mode == 'swap' && v.pairs.empty?
  return nil if v.pairs.empty? && v.splits.empty?
  if mode == 'split'
    cls, off, line = v.splits.sample(random: rng)
    kw = cls.is_a?(Prism::ModuleNode) ? 'module' : 'class'
    # The reopening names the class as the definition did, without the superclass.
    t = "end; #{kw} #{cls.constant_path.slice}\n"
    m = EMI.splice(src, [[off, 0, t]])
    return nil unless Prism.parse(m).success?
    return [m, ["split #{kw} #{cls.constant_path.slice} before line #{line}"]]
  end
  picks = v.pairs.sample(1 + rng.rand(opt[:edits]), random: rng)
  used = []
  edits = []
  desc = []
  picks.each do |a, b|
    sa, ea = a.location.start_offset, a.location.end_offset
    sb, eb = b.location.start_offset, b.location.end_offset
    next if used.any? { |s, e| sa < e && eb > s }
    used << [sa, eb]
    ta = src.byteslice(sa, ea - sa)
    tb = src.byteslice(sb, eb - sb)
    gap = src.byteslice(ea, sb - ea) # the separator (newlines, comments) stays where it is
    edits << [sa, eb - sa, tb + gap + ta]
    desc << "swap lines #{a.location.start_line} and #{b.location.start_line}: #{ta.lines.first.strip[0, 50]} <-> #{tb.lines.first.strip[0, 50]}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mutants: 4, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "reorder-#{opt[:mode]}")
  EMI.drive(opt, 'reorder') { |src, rng, _ctx| mutate(src, rng, opt) }
end
