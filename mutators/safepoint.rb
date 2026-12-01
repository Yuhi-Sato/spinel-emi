# GC safepoint injection: put an allocation in front of an operand that ran, and run the build under GC stress.
#
# Spinel's collector is precise, and each emitter registers the roots of its own temporaries. A value held in a C
# temporary while a later operand is evaluated (the receiver while the arguments are, an argument while the next one
# is) is safe only if its emitter registered it. Most operands allocate nothing, so a forgotten root stays hidden: no
# collection can run in that window. This tool opens the window without changing a value or a type:
#   x.m(a, b)  ->  x.m((Object.new; a), ("emi".dup; b))
#   [a, b]     ->  [a, (Object.new; b)]
#   f(k: a)    ->  f(k: ("emi".dup; a))
#   x.m(a)     ->  (Object.new; x).m(a)     the receiver as a compound expression, and a point where a collection may
#                                           run inside the enclosing expression, loop or block
# The allocation is a call, not a literal: an unused `[nil]` or `{}` in that position is a bug of its own in Spinel
# (the receiver's temporary is freed), and that one difference would cover the others.
#
# The run under GC stress (harness.rb, `--gc-stress`, on by default here) collects at every allocation and poisons what
# it frees, so a temporary that is not a root is lost at the wrap: the build crashes, the collector's own check stops
# it, or it prints the poison.
#
# Sites are the receiver and the arguments of a call (also of `yield` and `super`), the elements of an Array literal
# and the values of a Hash literal or of keyword arguments, on lines that CRuby's coverage says ran. A site is a local,
# an ivar, a call, a String, an Array or a number; a constant, a Symbol, a block and a splat keep their shape.
#
# Mutant 0 of a seed wraps every argument, element and value; mutant 1 every site, receivers too; the next ones a
# random half of the sites. Some differences need a wrapped receiver and a wrapped argument at once. But a wrapped
# receiver is also what Spinel most often refuses or compiles another way, since it reads a chain such as
# `x.lazy.map { }` or `"a b".split << 1` by its shape; so mutant 0 leaves the receivers alone.
#
# ruby mutators/safepoint.rb --limit 300 --mutants 3 [--gc-stress no] [--jobs 4] [--seed 1] [--out out/safepoint]
require_relative '../lib/harness'

ALLOCS = ['Object.new', '"emi".dup'].freeze
OPERANDS = [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::CallNode, Prism::StringNode,
            Prism::InterpolatedStringNode, Prism::ArrayNode, Prism::IntegerNode, Prism::FloatNode].freeze
NUMBERS = [Prism::IntegerNode, Prism::FloatNode].freeze
# Calls whose String argument is a name that Spinel reads at compile time.
NAME_CALLS = %w[define_method define_singleton_method alias_method attr attr_reader attr_writer attr_accessor].freeze

# Arithmetic on number literals is folded at compile time; left to run time by a wrap, `2**64` overflows.
def folded?(call)
  call.name.to_s !~ /\A\w/ && [call.receiver, *call.arguments&.arguments].all? { |x| NUMBERS.any? { |k| x.is_a?(k) } }
end

# [[start, stop, line, role]] of the operands on lines that ran.
def operand_sites(root, cov)
  sites = {}
  add = lambda do |n, role|
    next unless OPERANDS.any? { |k| n.is_a?(k) } && cov[n.location.start_line].to_i > 0
    next if n.respond_to?(:opening) && n.opening.to_s.start_with?('<<') # a heredoc: its text is on the lines below
    next if n.is_a?(Prism::ArrayNode) && !n.opening # an Array without brackets: `x.y = 1, 2`
    sites[[n.location.start_offset, n.location.end_offset]] ||= [n.location.start_line, role]
  end
  root.breadth_first_search do |n|
    case n
    when Prism::CallNode
      unless NAME_CALLS.include?(n.name.to_s) || folded?(n)
        add.call(n.receiver, 'recv')
        n.arguments&.arguments&.each { |a| add.call(a, 'arg') }
      end
    when Prism::YieldNode, Prism::SuperNode then n.arguments&.arguments&.each { |a| add.call(a, 'arg') }
    when Prism::ArrayNode then n.elements.each { |e| add.call(e, 'elem') } if n.opening == '['
    when Prism::HashNode, Prism::KeywordHashNode
      n.elements.each { |a| add.call(a.value, 'value') if a.is_a?(Prism::AssocNode) }
    end
    false
  end
  sites.map { |range, at| range + at }
end

def mutate(src, rng, ctx)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  sites = (ctx[:sites] ||= operand_sites(res.value, cov))
  return nil if sites.empty?
  picks =
    case ctx[:nth] = (ctx[:nth] || -1) + 1
    when 0 then sites.reject { |*, role| role == 'recv' }
    when 1 then sites
    else sites.select { rng.rand < 0.5 }
    end
  picks = [sites.sample(random: rng)] if picks.empty?
  edits = []
  desc = picks.map do |s, e, line, role|
    alloc = ALLOCS.sample(random: rng)
    edits << [s, 0, "(#{alloc}; "] << [e, 0, ')']
    "#{role} line #{line}: (#{alloc}; #{src.byteslice(s, e - s)[/.*/][0, 40]})"
  end
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, gc_stress: 'yes')
  opt[:out] ||= File.join(EMI::ROOT, 'out', 'safepoint')
  EMI.drive(opt, 'safepoint') { |src, rng, ctx| mutate(src, rng, ctx) }
end
