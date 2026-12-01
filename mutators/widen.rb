# Widen one value of a built-in method call to boxed, by rewriting only the expression.
#
# A value that may also hold another type is compiled along Spinel's boxed path, apart from the typed one; the two
# are separate implementations of the same built-in methods. This tool takes a built-in call that ran (a call with a
# receiver whose name no `def` or `attr_*` of the seed defines) and widens one of its positions:
#   recv    the receiver           `x.m(a)`  ->  `W(x).m(a)`
#   argN    the N-th argument      `x.m(a)`  ->  `x.m(W(a))`
#   answer  the call's answer      `x.m(a)`  ->  `W(x.m(a))`
# through one of the paths (each evaluates the expression once and answers it unchanged at run time):
#   dead    `(emi_w0 = E; emi_w0 = nil if ARGV.size > 99; emi_w0)`   a local that dead code also assigns nil
#   array   `[E, <other>][0]`                                         an element of a mixed Array
#   hash    `{ k: E, j: <other> }[:k]`                                a value of a mixed Hash
#   ivar    `EmiBox.new(E).v`                                         an ivar that dead code also sets to a String
#   param   `emi_id(E)`                                               a parameter a dead call also passes a String
#   block   `emi_y(E) { |emi_v| emi_v }`                              a block parameter a dead call also yields a String
# The last three use helpers (PRELUDES) put at the top of the program, after its leading comments.
#
# --exhaustive fills the table (call x position x path) of each seed instead of sampling: mutant i is entry i of the
# table in a fixed shuffled order, one widening per mutant, so --mutants caps the table. Without it, a mutant takes
# 1..--edits random entries that do not overlap.
#
# ruby mutators/widen.rb --limit 300 --mutants 4 [--path dead|array|hash|ivar|param|block|mix] [--exhaustive yes] [--out out/widen]
require_relative '../lib/harness'

OTHERS = ['nil', '"emi"', ':emi', '2.5', '[]'].freeze
PATHS = {
  'dead' => ->(e, k, _r) { "(emi_w#{k} = #{e}; emi_w#{k} = nil if ARGV.size > 99; emi_w#{k})" },
  'array' => ->(e, _k, r) { "[#{e}, #{OTHERS.sample(random: r)}][0]" },
  'hash' => ->(e, _k, r) { "{ k: #{e}, j: #{OTHERS.sample(random: r)} }[:k]" },
  'ivar' => ->(e, _k, _r) { "EmiBox.new(#{e}).v" },
  'param' => ->(e, _k, _r) { "emi_id(#{e})" },
  'block' => ->(e, _k, _r) { "emi_y(#{e}) { |emi_v| emi_v }" }
}.freeze
PRELUDES = {
  'ivar' => <<~RUBY,
    class EmiBox
      def initialize(v) = @v = v
      def v = @v
    end
    EmiBox.new("emi") if ARGV.size > 99
  RUBY
  'param' => <<~RUBY,
    def emi_id(v) = v
    emi_id("emi") if ARGV.size > 99
  RUBY
  'block' => <<~RUBY
    def emi_y(v) = yield(v)
    emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
  RUBY
}.freeze
ATTRS = %w[attr_reader attr_writer attr_accessor attr].freeze
# Argument nodes that are not a plain expression in their position.
NOT_EXPR = [Prism::SplatNode, Prism::BlockArgumentNode, Prism::KeywordHashNode, Prism::ForwardingArgumentsNode].freeze

# Names the seed defines itself: calls to them are not built-in calls.
def user_names(root)
  names = {}
  root.breadth_first_search do |n|
    case n
    when Prism::DefNode then names[n.name.to_s] = true
    when Prism::CallNode
      if n.receiver.nil? && ATTRS.include?(n.name.to_s) && n.arguments
        n.arguments.arguments.each do |a|
          next unless a.is_a?(Prism::SymbolNode)
          names[a.unescaped] = names["#{a.unescaped}="] = true
        end
      end
    end
    false
  end
  names
end

# [[position, node]] of every built-in call that ran.
def widen_sites(root, cov)
  user = user_names(root)
  sites = []
  root.breadth_first_search do |n|
    next false unless n.is_a?(Prism::CallNode) && n.receiver && !user[n.name.to_s]
    next false unless (c = cov[n.location.start_line]) && c > 0
    sites << ['recv', n, n.receiver]
    (n.arguments&.arguments || []).each_with_index do |a, i|
      sites << ["arg#{i}", n, a] unless NOT_EXPR.any? { |k| a.is_a?(k) }
    end
    sites << ['answer', n, n] unless n.name.to_s.match?(/\A(\w+|\[\])=\z/) # a setter answers its argument
    false
  end
  sites
end

def table(sites, paths)
  sites.flat_map { |pos, call, node| paths.map { |p| [pos, call, node, p] } }
end

def edit(src, (pos, call, node, path), k, rng)
  e = src.byteslice(node.location.start_offset, node.location.length)
  t = PATHS.fetch(path).call(e, k, rng)
  [[node.location.start_offset, node.location.length, t],
   "#{path} #{pos} line #{call.location.start_line}: .#{call.name} #{e[0, 40].inspect}"]
end

# After the leading comment lines (magic comments must stay first).
def prelude_offset(src)
  src.b.match(/\A(?:[ \t]*#[^\n]*\n)*/)[0].bytesize
end

def mutate(src, rng, ctx, opt)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  paths = opt[:path] == 'mix' ? PATHS.keys : [opt[:path]]
  if opt[:exhaustive]
    ctx[:table] ||= table(widen_sites(res.value, cov), paths).shuffle(random: Random.new(opt[:seed]))
    entry = ctx[:table].shift or return nil
    picks = [entry]
  else
    t = table(widen_sites(res.value, cov), paths)
    return nil if t.empty?
    picks = []
    t.sample(1 + rng.rand(opt[:edits]), random: rng).each do |en|
      a, b = en[2].location.start_offset, en[2].location.end_offset
      picks << en unless picks.any? { |x| a < x[2].location.end_offset && b > x[2].location.start_offset }
    end
  end
  edits, desc = picks.each_with_index.map { |en, k| edit(src, en, k, rng) }.transpose
  m = EMI.splice(src, edits)
  # the edits start at or after the leading comments, so the offset is the same in m
  prelude = picks.map { |en| PRELUDES[en[3]] }.compact.uniq.join
  m = EMI.splice(m, [[prelude_offset(src), 0, prelude]]) unless prelude.empty?
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, path: 'mix', exhaustive: nil, mutants: 4)
  opt[:out] ||= File.join(EMI::ROOT, 'out', "widen-#{opt[:path]}")
  EMI.drive(opt, 'widen') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
