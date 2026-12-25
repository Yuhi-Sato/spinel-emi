# EMI by writing a block another way: the same loop or block that ran, with other parameters or another iterator.
#
# Spinel compiles a block from the shape of its parameters and of the call it stands on, for most built-in iterators in
# code of their own. Each form below hands the same values to the same body:
#
#   it           `{ |v| v + 1 }`      ->  `{ it + 1 }`
#   numbered     `{ |a, b| a + b }`   ->  `{ _1 + _2 }`
#   destructure  `{ |a, b| S }`       ->  `{ |(a, b)| S }`, `{ |emi_a0| a, b = emi_a0; S }`, `{ |(a, *emi_r0)| b = *emi_r0; S }`
#   more         `{ |v| S }`          ->  `{ |v, emi_o0 = 1| S }`, `{ |v, *| S }`, `{ |v = nil| S }`, `{ |v, emi_k0: 1| S }`, ...
#   rest         `{ |v| S }`          ->  `{ |*emi_a0| v = emi_a0[0]; S }`
#   next         `{ |v| S }`          ->  `{ |v| next (S) }`
#   for          `x.each { |v| S }`   ->  `for v in x do S end`, `n.times { }` -> `for i in 0...n`
#   iter         another iterator:        `each_with_index`, `each_entry`, `each_with_object(nil)`, `0.upto(n - 1)`,
#                                         `flat_map { [S] }`, `reject { !S }`, `!none? { S }`, ...
#
# Where a form does change what the program prints (a lambda's arity, an Array that `|v, *|` takes apart), the check with
# CRuby drops the mutant. Sites are calls with a literal block on lines that CRuby's line coverage says ran, except calls
# that declare or change self. A seed with no such block is skipped before it is built.
#
# ruby mutators/blockform.rb --limit 200 --mutants 3
#   [--mode mix|it|numbered|destructure|more|rest|next|for|iter] [--jobs 4] [--seed 1] [--out out/blockform]
require_relative '../lib/harness'

SKIP_NAMES = %i[send __send__ public_send lambda proc loop at_exit
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                define define_method define_singleton_method refine].freeze
MODES = %w[it numbered destructure more rest next for iter].freeze
SCOPES = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode].freeze
JUMPS = [Prism::BreakNode, Prism::NextNode, Prism::RedoNode].freeze

class BlockSites < Prism::Visitor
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
    b = n.block
    return false unless b.is_a?(Prism::BlockNode) && b.body.is_a?(Prism::StatementsNode)
    return false if SKIP_NAMES.include?(n.name) || b.slice.match?(/<<[~-]?["'`A-Z]/) # a heredoc's text may be outside
    !(n.name == :new && %w[Class Module Struct].include?(n.receiver&.slice))
  end
end

def nodes_in(node) = node.compact_child_nodes.flat_map { |c| [c, *nodes_in(c)] }

# Every form of the block of `node`: [[mode, offset, length, replacement], ...]. `id` keeps the new names apart.
def forms(node, id)
  block = node.block
  text = block.body.slice
  inner = nodes_in(block.body)
  loc = block.location
  out = []
  write = lambda do |mode, params, body|
    out << [mode, loc.start_offset, loc.length, "{ #{"|#{params}| " if params}#{body}\n}"]
  end
  ps = block.parameters
  return out unless ps.nil? || ps.is_a?(Prism::BlockParametersNode)
  write['next', ps&.slice&.delete_prefix('|')&.delete_suffix('|'), "next (#{text}\n)"]
  req = ps&.parameters&.requireds.to_a
  return out if req.empty? || !ps.locals.empty? || !ps.parameters.compact_child_nodes.all?(Prism::RequiredParameterNode)

  names = req.map(&:name)
  implicit_forms(block, names, inner).each { |mode, body| write[mode, nil, body] }
  first, *others = names
  list = names.join(', ')
  a = "emi_a#{id}"
  if others.empty?
    ["#{first}, emi_o#{id} = 1", "#{first}, *", "#{first} = nil", "#{first}, emi_k#{id}: 1", "#{first}, &emi_b#{id}"]
      .each { |params| write['more', params, text] }
    write['rest', "*#{a}", "#{first} = #{a}[0]; #{text}"]
  else
    write['destructure', "(#{list})", text]
    write['destructure', a, "#{list} = #{a}; #{text}"]
    write['destructure', "(#{first}, *emi_r#{id})", "#{others.join(', ')} = *emi_r#{id}; #{text}"]
    write['rest', "*#{a}", "#{list} = *#{a}; #{text}"]
    write['rest', "#{first}, *#{a}", "#{others.join(', ')} = *#{a}; #{text}"]
  end
  whole = node.location
  iterators(node, names, text, inner, id).each { |mode, t| out << [mode, whole.start_offset, whole.length, t] }
  out
end

# The body with its parameters read as `it` or `_1`, `_2`: only when it reads them, never writes them, and has no scope
# of its own inside.
def implicit_forms(block, names, inner)
  return [] if names.size > 2 || inner.any? { |x| SCOPES.include?(x.class) || x.is_a?(Prism::ImplicitNode) }
  uses = inner.select { |x| x.class.name.include?('LocalVariable') && names.include?(x.name) }
  return [] unless uses.all?(Prism::LocalVariableReadNode) && uses.map(&:name).include?(names.last)
  base = block.body.location.start_offset
  put = lambda do |&name|
    EMI.splice(block.body.slice, uses.map { |u| [u.location.start_offset - base, u.location.length, name[u.name]] })
  end
  forms = [['numbered', put.call { |n| "_#{names.index(n) + 1}" }]]
  forms << ['it', put.call { 'it' }] if names.size == 1 && RUBY_VERSION >= '3.4'
  forms
end

# The call written with `for` or with another iterator: [[mode, text], ...].
def iterators(node, names, text, inner, id)
  return [] unless node.receiver && node.arguments.nil? && !node.safe_navigation?
  x = node.receiver.slice
  list = names.join(', ')
  one = names.size == 1 ? list : "(#{list})"
  jumps = inner.any? { |n| JUMPS.include?(n.class) }
  forms =
    case node.name
    when :each
      [['for', "(for #{list} in (#{x}) do #{text}\nend)"],
       ['iter', "(#{x}).each_with_index { |#{one}, emi_i#{id}| #{text}\n}"],
       ['iter', "(#{x}).each_entry { |#{list}| #{text}\n}"],
       ['iter', "(#{x}).each_with_object(nil) { |#{one}, emi_i#{id}| #{text}\n}"]]
    when :times
      [['for', "(for #{list} in 0...(#{x}) do #{text}\nend)"],
       ['iter', "0.upto((#{x}) - 1) { |#{list}| #{text}\n}"], ['iter', "0.step((#{x}) - 1) { |#{list}| #{text}\n}"]]
    when :map, :collect
      [['iter', "(#{x}).flat_map { |#{list}| [(#{text}\n)] }"],
       ['iter', "(#{x}).each_with_object([]) { |#{one}, emi_m#{id}| emi_m#{id} << (#{text}\n) }"],
       ['iter', "(#{x}).each_with_index.map { |#{one}, emi_i#{id}| #{text}\n}"]]
    when :select, :filter
      [['iter', "(#{x}).reject { |#{list}| !(#{text}\n) }"], ['iter', "(#{x}).partition { |#{list}| (#{text}\n) }[0]"]]
    when :any? then [['iter', "(!(#{x}).none? { |#{list}| #{text}\n})"]]
    when :all? then [['iter', "(!(#{x}).any? { |#{list}| !(#{text}\n) })"]]
    else []
    end
  jumps && !%i[each times].include?(node.name) ? [] : forms
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = BlockSites.new(cov)
  res.value.accept(v)
  taken = []
  edits = []
  desc = []
  # a mode first, then a site that can take it: `next` fits every block and would crowd the others out
  sites = v.sites.map { |n| [n, forms(n, 0).map(&:first).uniq] }
  modes = opt[:mode] == 'mix' ? MODES.select { |m| sites.any? { |_, ms| ms.include?(m) } } : [opt[:mode]]
  (1 + rng.rand(opt[:edits])).times do |id|
    mode = modes.sample(random: rng) or break
    node, = sites.select { |_, ms| ms.include?(mode) }.sample(random: rng)
    next if node.nil?
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    _, *edit = forms(node, id).select { |m, *| m == mode }.sample(random: rng)
    taken << [loc.start_offset, loc.end_offset]
    edits << edit
    desc << "#{mode} line #{loc.start_line}: #{node.name}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

# Whether the seed has a block to rewrite at all, whatever ran.
def any_block?(src)
  res = Prism.parse(src)
  return false unless res.success?
  v = BlockSites.new(Hash.new(1))
  res.value.accept(v)
  !v.sites.empty?
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "blockform-#{opt[:mode]}")
  EMI.drive(opt, 'blockform', prefilter: ->(src, _ctx) { any_block?(src) }) { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
