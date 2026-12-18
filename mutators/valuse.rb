# EMI by changing whether a statement's value is used (value-position mutation).
#
# Spinel emits different C for an expression depending on whether its value is needed (a statement, or `x = expr`).
# These edits keep what the program prints but flip that, on statements that CRuby's line coverage says ran:
#
#   use      a statement whose value was not needed now has its value kept:
#              `emi_u0 = (S)`, `emi_u0 = (S); p emi_u0 if ARGV.any?`, `$emi_u0 = (S)`, `[(S)]`, `(S).tap { }`
#   discard  a statement that is the last of its body (so its value was the body's value) gets `; nil` after it.
#            That changes the value of the body, so it is kept only when CRuby still prints the same
#            (the value was not used by the caller).
#
# Sites are statements whose value matters to codegen: calls (destructive methods, `[]=`, `<<`), `||=` / `&&=` / `+=`
# on any target, multiple assignment, `begin` / `rescue` / `ensure`, `case` (`when` and `in`), `if` / `unless`,
# `while` / `until`, `yield`, `super`.
#
# Calls on self that Spinel reads as declarations of the class body (`include`, `prepend`, `define_method`, `attr_*`,
# `private`, `private_constant`, ...) are left alone unless `--decl keep`: Spinel takes them only as statements, and
# with their value used it raises NotImplementedError or, for some, drops the declaration without a word
# (results/2026-12-18-valuse-split).
#
# ruby mutators/valuse.rb --limit 200 --mutants 4 [--mode mix|use|discard] [--decl skip|keep] [--jobs 4] [--seed 1]
#   [--out out/valuse]
require_relative '../lib/harness'

SITE_NODES = [
  Prism::CallNode, Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode,
  Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode,
  Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
  Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
  Prism::GlobalVariableOperatorWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode,
  Prism::ConstantOrWriteNode, Prism::MultiWriteNode, Prism::BeginNode, Prism::CaseNode, Prism::CaseMatchNode,
  Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode, Prism::YieldNode, Prism::SuperNode,
  Prism::ForwardingSuperNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
].freeze

# text that cannot be put in an expression position or whose value is bound to its place
UNSAFE = /\b(break|next|redo|retry|return|__method__|binding|block_given\?)\b|\A\s*(def|class|module|alias|undef|BEGIN|END)\b/

DECL = %i[include prepend extend define_method define_singleton_method attr attr_reader attr_writer attr_accessor
          private public protected module_function private_constant public_constant private_class_method
          public_class_method using refine].freeze

def decl_call?(node) = node.is_a?(Prism::CallNode) && node.receiver.nil? && DECL.include?(node.name)

class ValueSites < Prism::Visitor
  attr_reader :sites

  def initialize(cov, src, keep_decl: false)
    @keep_decl = keep_decl
    @cov = cov
    @src = src
    @sites = []
    @no_site = 0
    super()
  end

  def visit_embedded_statements_node(n)
    @no_site += 1
    super
  ensure
    @no_site -= 1
  end

  def visit_statements_node(n)
    n.body.each_with_index do |s, i|
      if @no_site.zero? && SITE_NODES.any? { |c| s.is_a?(c) } && (@keep_decl || !decl_call?(s)) && (c = @cov[s.location.start_line]) && c > 0
        text = @src.byteslice(s.location.start_offset, s.location.length)
        @sites << { start: s.location.start_offset, stop: s.location.end_offset, text: text,
                    last: i == n.body.size - 1, line: s.location.start_line, node: s.class } if text !~ UNSAFE
      end
      visit(s)
    end
  end
end

USES = [
  ->(s, k, _last) { ["emi_u#{k} = (", ")", s] },
  ->(s, k, _last) { ["emi_u#{k} = (", "); p emi_u#{k} if ARGV.any?", s] },
  ->(s, k, _last) { ["emi_u#{k} = (", "); emi_u#{k}.inspect if ARGV.any?", s] },
  ->(s, k, _last) { ["$emi_u#{k} = (", ")", s] },
  ->(s, k, _last) { ["(", ").tap { }", s] },
  ->(s, k, last) { last ? nil : ["[(", ")]", s] }
].freeze

def mutate(src, rng, ctx, opt)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = ValueSites.new(cov, src, keep_decl: opt[:decl] == 'keep')
  res.value.accept(v)
  sites = v.sites
  return nil if sites.empty?
  n = 1 + rng.rand(opt[:edits])
  picks = sites.sample(n, random: rng)
  taken = []
  inserts = []
  desc = []
  picks.each_with_index do |site, k|
    next if taken.any? { |a, b| site[:start] < b && site[:stop] > a }
    mode = opt[:mode] == 'mix' ? %w[use use discard].sample(random: rng) : opt[:mode]
    mode = 'use' if mode == 'discard' && !site[:last]
    if mode == 'discard'
      inserts << [site[:stop], '; nil']
      desc << "discard line #{site[:line]} (#{site[:node].name.split('::').last}): …; nil"
    else
      pre, post, = USES.sample(random: rng).call(site[:text], k, site[:last])&.then { |x| x } || ['emi_u = (', ')']
      inserts << [site[:start], pre] << [site[:stop], post]
      desc << "use line #{site[:line]} (#{site[:node].name.split('::').last}): #{pre}…#{post}"
    end
    taken << [site[:start], site[:stop]]
  end
  return nil if inserts.empty?
  out = src.b.dup
  inserts.sort_by { |o, _| -o }.each { |o, t| out.insert(o, t.b) }
  m = out.force_encoding('UTF-8')
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix', decl: 'skip', mutants: 4)
  opt[:out] ||= File.join(EMI::ROOT, 'out', "valuse-#{opt[:mode]}")
  EMI.drive(opt, 'valuse') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
