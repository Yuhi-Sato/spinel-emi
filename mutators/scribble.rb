# EMI by scribbling: change a value in place where another one must not see it.
#
# Every call that answers a new object answers one that nothing else holds, and a copy is apart from what it was copied
# from. Spinel shares storage where it thinks no one can tell (a cached String, a slice of a buffer, a copy made late),
# so a change to one can show in the other. With `emi_t.clear` standing for any of the changes in CHANGES:
#
#   answer    `x.m(a)`  ->  `(begin; emi_t0 = (x.m(a)); emi_t0.clear; rescue StandardError; end; x.m(a))`
#             the call answers the same again, whatever was done to its first answer
#   receiver  `x.m(a)`  ->  `(emi_t0 = x.dup; abort if Module === emi_t0; emi_v0 = (emi_t0.m(a));
#                            (begin; emi_t0.clear; rescue StandardError; end); emi_v0)`
#             the call answers the same on a copy, and the answer stays when the copy changes
#   argument  `x.m(a)`  ->  the same with a copy of the first argument
#
# Where CRuby does share (`x.itself`, `h[:k]`), or the call has an effect of its own, the check with CRuby drops the
# mutant. The `abort` makes CRuby drop a copy of a class or module, which Spinel documents that it does not support. A change the value has no method for raises, and the rescue goes on. Sites are named calls with a receiver on
# lines that CRuby's line coverage says ran, whose receiver and arguments are variables and literals (they are
# evaluated twice), except calls that declare, calls that answer their receiver, and those that answer no new object.
#
# ruby mutators/scribble.rb --limit 200 --mutants 3 [--mode mix|answer|receiver|argument] [--jobs 4]
#   [--seed 1] [--out out/scribble]
require_relative '../lib/harness'

SKIP_NAMES = %i[send __send__ public_send method public_method instance_method lambda proc raise loop catch throw at_exit
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                instance_variable_get instance_variable_set const_get const_set
                include prepend extend define define_method define_singleton_method alias_method undef_method
                remove_method attr attr_reader attr_writer attr_accessor private public protected module_function
                private_constant public_constant private_class_method public_class_method using refine
                exit exit! abort sleep fork exec system resume
                puts print p pp push append unshift prepend insert concat store replace clear delete delete_at
                delete_if keep_if shift pop update fill each tap itself freeze
                size length count hash class object_id].freeze
# `T` is the value to change.
CHANGES = ['T.clear', 'T.reverse!', 'T << T[0]', 'T.concat(T)', 'T[0] = T[-1]', 'T.replace(T + T)', 'T.shift', 'T.pop',
           'T.upcase!', 'T.insert(1, T[0])', 'T.rotate!', 'T.delete(T.first)', 'T.uniq!'].freeze
PURE = [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::IntegerNode, Prism::FloatNode,
        Prism::StringNode, Prism::SymbolNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode,
        Prism::HashNode, Prism::AssocNode, Prism::RangeNode].freeze
# Values that have no copy of their own to change.
IMMEDIATE = [Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode, Prism::NilNode, Prism::TrueNode,
             Prism::FalseNode, Prism::AssocNode].freeze
MODES = %w[answer receiver argument].freeze

class ScribbleSites < Prism::Visitor
  attr_reader :sites

  def initialize(cov)
    @cov = cov
    @sites = []
    super()
  end

  def visit_call_node(n)
    @sites << n if @cov[n.location.start_line].to_i.positive? && site?(n)
    super
  end

  def site?(n)
    return false unless n.receiver && n.message_loc && !n.attribute_write? && !n.safe_navigation?
    return false if SKIP_NAMES.include?(n.name) || !n.name.match?(/\A[[:alpha:]_][^!?]*\z/)
    return false if n.slice.match?(/<<[~-]?["'`A-Z]/) # a heredoc's text is outside the call
    return false unless pure?(n.receiver) && n.arguments&.arguments.to_a.all? { |a| pure?(a) }
    n.block.nil? || (n.block.is_a?(Prism::BlockNode) && !n.block.slice.match?(/\b(?:break|return)\b/))
  end

  def pure?(node) = PURE.include?(node.class) && node.compact_child_nodes.all? { |c| pure?(c) }
end

# The value whose copy is changed in each mode the call allows (nil in `answer`, which changes the answer).
def targets(node)
  t = { 'answer' => nil, 'receiver' => node.receiver, 'argument' => node.arguments&.arguments&.first }
  t.reject { |mode, n| mode != 'answer' && (n.nil? || IMMEDIATE.include?(n.class)) }
end

def scribble(node, target, change, k)
  call = node.slice
  change = change.gsub(/\bT\b/, "emi_t#{k}")
  return "(begin; emi_t#{k} = (#{call}); #{change}; rescue StandardError; end; #{call})" unless target
  from = target.location.start_offset - node.location.start_offset
  on_copy = EMI.splice(call, [[from, target.location.length, "emi_t#{k}"]])
  "(emi_t#{k} = #{target.slice}.dup; abort if Module === emi_t#{k}; emi_v#{k} = (#{on_copy}); (begin; #{change}; rescue StandardError; end); emi_v#{k})"
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = ScribbleSites.new(cov)
  res.value.accept(v)
  sites = v.sites.map { |n| [n, targets(n)] }
  sites.each { |_, t| t.select! { |mode, _| mode == opt[:mode] } } unless opt[:mode] == 'mix'
  sites.reject! { |_, t| t.empty? }
  taken = []
  edits = []
  desc = []
  sites.sample(1 + rng.rand(opt[:edits]), random: rng).each_with_index do |(node, t), k|
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    mode = t.keys.sample(random: rng)
    change = CHANGES.sample(random: rng)
    taken << [loc.start_offset, loc.end_offset]
    edits << [loc.start_offset, loc.length, scribble(node, t[mode], change, k)]
    desc << "#{mode} line #{loc.start_line}: #{node.slice.lines.first.strip[0, 80]} with #{change}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "scribble-#{opt[:mode]}")
  EMI.drive(opt, 'scribble') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
