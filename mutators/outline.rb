# EMI by outlining: move a call that ran into a method, a lambda or an object of its own, with this one call site.
#
# Spinel compiles a call where its receiver and arguments stand. Here they become parameters or ivars first, so the same
# call is compiled again from types that came through a method's signature, its splat, its keywords or its block. The
# helper has one caller, so nothing gets wider (widen.rb does that) and the call keeps its name (indirect.rb hides it).
#
#   def      `x.m(a)`        ->  `emi_f0(x, a)` with `def emi_f0(emi_r, emi_a0) = emi_r.m(emi_a0)`
#   kw       `x.m(a)`        ->  `emi_f0(emi_r: (x), emi_a0: (a))`, required keywords
#   rest     `x.m(a)`        ->  `emi_f0(x, a)` with `def emi_f0(emi_r, *emi_a) = emi_r.m(*emi_a)`
#   forward  `x.m(a)`        ->  `emi_f0(x, a)` with `def emi_f0(emi_r, ...) = emi_r.m(...)`
#   lambda   `x.m(a)`        ->  `->(emi_r, emi_a0) { emi_r.m(emi_a0) }.call(x, a)`
#   obj      `x.m(a)`        ->  `EmiCall0.new(x, a).run`, which reads them back from ivars
#   block    `x.m(a) { S }`  ->  `emi_f0(x, a) { S }`, which passes the block on as `&emi_b`, `yield` or `emi_b.call`
#
# `--mode run` moves a run of 1, 2, 4 or 8 statements instead of a call (extract method). Locals that the run reads from
# before go in, and the one that later code reads comes back:
#
#   run      `x = [v]; y = f(x); p y`  ->  `def emi_f0(v); x = [v]; y = f(x); y; end; y = emi_f0(v); p y`
#
# The helper is a method beside the code (positional parameters, keywords, or one that yields to a block holding the
# run), or at the top level also a method of a module or of an object of its own. `mix` leaves `run` out.
#
# Sites are calls with a receiver (named calls, `x[i]`, operators) on lines that CRuby's line coverage says ran. Left
# alone: a constant or `x.class` as the receiver (it would make the helper hold a class), calls that declare or read
# the caller's frame, blocks with `break`, `**` (Spinel folds a literal power into a Bignum, and documents that another
# overflows) and `lazy` (Spinel refuses a lazy chain that leaves its expression).
#
# ruby mutators/outline.rb --limit 200 --mutants 3 [--mode mix|def|kw|rest|forward|lambda|obj|block|run]
#   [--jobs 4] [--seed 1] [--out out/outline]
require_relative '../lib/harness'

SKIP_NAMES = %i[send __send__ public_send method public_method instance_method binding block_given? local_variables
                __method__ lambda proc raise loop catch throw require require_relative at_exit
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                instance_variable_get instance_variable_set const_get const_set
                include prepend extend define define_method define_singleton_method alias_method undef_method
                remove_method attr attr_reader attr_writer attr_accessor private public protected module_function
                private_constant public_constant private_class_method public_class_method using refine
                class =~ ! ** lazy].freeze
OTHER_ARGS = [Prism::SplatNode, Prism::BlockArgumentNode, Prism::KeywordHashNode, Prism::ForwardingArgumentsNode].freeze
MODES = %w[def kw rest forward lambda obj block].freeze

class OutlineSites < Prism::Visitor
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
    r = n.receiver
    return false unless r && n.message_loc && !n.attribute_write? && !n.safe_navigation? && !SKIP_NAMES.include?(n.name)
    return false if [Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode].include?(r.class)
    return false if r.is_a?(Prism::CallNode) && r.name == :class && r.receiver
    return false if n.slice.match?(/<<[~-]?["'`A-Z]/) # a heredoc's text is outside the call
    return false if n.arguments&.arguments&.any? { |a| OTHER_ARGS.include?(a.class) }
    return true if n.block.nil?
    n.block.is_a?(Prism::BlockNode) && !operator?(n) && !n.block.slice.match?(/\bbreak\b/)
  end

  def operator?(n) = !n.name.match?(/\A[[:alpha:]_]/)
end

# The call `node` written on other operands, with `block` after it.
def call_on(node, recv, args, block = '')
  return "#{recv}[#{args.join(', ')}]" if node.name == :[]
  unless node.name.match?(/\A[[:alpha:]_]/)
    return args.empty? ? "#{node.name.to_s.delete_suffix('@')}#{recv}" : "#{recv} #{node.name} #{args[0]}"
  end
  "#{recv}.#{node.name}#{"(#{args.join(', ')})" unless args.empty?}#{block}"
end

# The modes the call can take.
def modes_for(node)
  return %w[block] if node.block
  return %w[def kw lambda obj] if node.arguments.nil? || !node.name.match?(/\A[[:alpha:]_]/)
  MODES - %w[block]
end

# [helper or nil, the text that replaces the call]
def outline(node, mode, id, rng)
  args = node.arguments&.arguments || []
  names = args.each_index.map { |i| "emi_a#{i}" }
  params = ['emi_r', *names]
  given = [node.receiver, *args].map(&:slice)
  f = "emi_f#{id}"
  case mode
  when 'def' then ["def #{f}(#{params.join(', ')}) = #{call_on(node, 'emi_r', names)}", "#{f}(#{given.join(', ')})"]
  when 'kw'
    ["def #{f}(#{params.map { |x| "#{x}:" }.join(', ')}) = #{call_on(node, 'emi_r', names)}",
     "#{f}(#{params.zip(given).map { |x, v| "#{x}: (#{v})" }.join(', ')})"]
  when 'rest' then ["def #{f}(emi_r, *emi_a) = emi_r.#{node.name}(*emi_a)", "#{f}(#{given.join(', ')})"]
  when 'forward' then ["def #{f}(emi_r, ...) = emi_r.#{node.name}(...)", "#{f}(#{given.join(', ')})"]
  when 'lambda' then [nil, "->(#{params.join(', ')}) { #{call_on(node, 'emi_r', names)} }.call(#{given.join(', ')})"]
  when 'obj'
    ["class EmiCall#{id}; def initialize(#{params.join(', ')}); #{params.map { |x| "@#{x} = #{x}" }.join('; ')}; end; " \
     "def run = #{call_on(node, '@emi_r', names.map { |x| "@#{x}" })}; end",
     "EmiCall#{id}.new(#{given.join(', ')}).run"]
  when 'block'
    ps = node.block.parameters
    size = ps.is_a?(Prism::BlockParametersNode) ? ps.parameters&.requireds.to_a.size : 1
    vars = Array.new([size, 1].max) { |i| "emi_v#{i}" }.join(', ')
    own, body = [[', &emi_b', ['&emi_b']], ['', " { |#{vars}| yield(#{vars}) }"],
                 [', &emi_b', " { |#{vars}| emi_b.call(#{vars}) }"]].sample(random: rng)
    call = body.is_a?(Array) ? call_on(node, 'emi_r', names + body) : call_on(node, 'emi_r', names, body)
    ["def #{f}(#{params.join(', ')}#{own}) = #{call}", "#{f}(#{given.join(', ')}) #{node.block.slice}"]
  else raise ArgumentError, "unknown --mode #{mode}"
  end
end

# The statements that a run may not hold: they declare, leave the body, or read its block or its frame.
NOT_MOVED = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ConstantWriteNode,
             Prism::ConstantPathWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode,
             Prism::ConstantTargetNode, Prism::AliasMethodNode, Prism::UndefNode, Prism::ReturnNode, Prism::BreakNode,
             Prism::NextNode, Prism::RedoNode, Prism::RetryNode, Prism::YieldNode, Prism::SuperNode,
             Prism::ForwardingSuperNode, Prism::ForwardingArgumentsNode, Prism::MatchWriteNode,
             Prism::NumberedReferenceReadNode, Prism::BackReferenceReadNode].freeze
LOCAL_READS = [Prism::LocalVariableReadNode].freeze
LOCAL_WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
                Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze
SCOPES = [Prism::BlockNode, Prism::LambdaNode].freeze
SELFS = [Prism::SelfNode, Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
         Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableOperatorWriteNode].freeze

class RunSites < Prism::Visitor
  attr_reader :runs

  Run = Struct.new(:host, :stmts, :takes, :gives)

  def initialize(cov)
    @cov = cov
    @runs = [] # host: the DefNode that holds the run, or nil at the top level
    super()
  end

  def visit_program_node(n)
    collect(nil, n.statements.body, [])
    super
  end

  def visit_def_node(n)
    if n.body.is_a?(Prism::StatementsNode) && (n.receiver.nil? || n.receiver.is_a?(Prism::SelfNode)) && !n.equal_loc
      ps = n.parameters
      named = ps ? [*ps.requireds, *ps.optionals, ps.rest, *ps.posts, *ps.keywords, ps.keyword_rest, ps.block] : []
      collect(n, n.body.body, named.compact.filter_map { |x| x.name if x.respond_to?(:name) })
    end
    super
  end

  private

  def collect(host, body, params)
    return if host && body.size < 2
    body.each_index do |i|
      [1, 2, 4, 8].each do |size|
        run = body[i, size]
        next if run.size < size || !@cov[run[0].location.start_line].to_i.positive? || !movable?(run)
        names, writes = locals_of(run)
        takes = names & (params + locals_of(body[0...i])[1])
        gives = writes & locals_of(body[(i + size)..])[0]
        @runs << Run.new(host, run, takes, gives[0]) if takes.size < 4 && gives.size < 2
      end
    end
  end

  # The locals of the body itself (not of a block in it) that `nodes` name: [names read or written, names written].
  def locals_of(nodes, level = 0, all = [], writes = [])
    nodes.each do |n|
      write = LOCAL_WRITES.include?(n.class)
      if (write || LOCAL_READS.include?(n.class)) && n.depth == level
        all << n.name
        writes << n.name if write
      end
      locals_of(n.compact_child_nodes, level + (SCOPES.include?(n.class) ? 1 : 0), all, writes)
    end
    [all.uniq, writes.uniq]
  end

  def movable?(nodes)
    nodes.all? do |n|
      next false if NOT_MOVED.include?(n.class)
      next false if n.is_a?(Prism::CallNode) && SKIP_NAMES.include?(n.name) && n.receiver.nil? && n.name != :raise
      next false if n.respond_to?(:opening_loc) && n.opening_loc&.slice.to_s.start_with?('<<')
      movable?(n.compact_child_nodes)
    end
  end
end

# The edits that put the helper in and the call in place of the run, and the helper's form.
def outline_run(run, src, rng)
  from, to = run.stmts[0].location.start_offset, run.stmts[-1].location.end_offset
  text = src.byteslice(from, to - from)
  body = run.gives ? "#{text}\n#{run.gives}" : text
  list = run.takes.join(', ')
  forms = run.takes.empty? ? %w[def] : %w[def kw yield]
  forms += %w[module object] if run.host.nil? && !run.stmts.any? { |n| uses_self?(n) }
  on = run.host&.receiver ? 'self.' : ''
  form = forms.sample(random: rng)
  helper, call =
    case form
    when 'def' then ["def #{on}emi_f0(#{list})\n#{body}\nend\n", "emi_f0(#{list})"]
    when 'kw'
      ["def #{on}emi_f0(#{run.takes.map { |x| "#{x}:" }.join(', ')})\n#{body}\nend\n",
       "emi_f0(#{run.takes.map { |x| "#{x}: #{x}" }.join(', ')})"]
    when 'yield' then ["def #{on}emi_f0(#{list}) = yield(#{list})\n", "emi_f0(#{list}) { |#{list}|\n#{body}\n}"]
    when 'module' then ["module EmiRun; def self.run(#{list})\n#{body}\nend; end\n", "EmiRun.run(#{list})"]
    else ["class EmiRun; def run(#{list})\n#{body}\nend; end\n", "EmiRun.new.run(#{list})"]
    end
  call = "#{run.gives} = #{call}" if run.gives
  return [[[from, to - from, helper + call]], form] unless run.host
  # after the method, so that a `private` in front of its `def` stays its own
  [[[run.host.location.end_offset, 0, "\n#{helper.chomp}"], [from, to - from, call]], form]
end

def uses_self?(n) = SELFS.include?(n.class) || n.compact_child_nodes.any? { |c| uses_self?(c) }

def mutate_run(src, rng, cov, tree)
  v = RunSites.new(cov)
  tree.accept(v)
  # one size first: a body has many more places for a short run
  runs = v.runs.group_by { |r| r.stmts.size }.sort.map(&:last).sample(random: rng) or return nil
  run = runs.sample(random: rng)
  edits, form = outline_run(run, src, rng)
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, ["run #{form} line #{run.stmts[0].location.start_line}: #{run.stmts.size} from #{run.stmts[0].slice.lines.first.strip[0, 70]}"]]
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', 'run', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  return mutate_run(src, rng, cov, res.value) if opt[:mode] == 'run'
  v = OutlineSites.new(cov)
  res.value.accept(v)
  sites = v.sites
  sites = sites.select { |n| modes_for(n).include?(opt[:mode]) } unless opt[:mode] == 'mix'
  taken = []
  edits = []
  helpers = []
  desc = []
  sites.sample(1 + rng.rand(opt[:edits]), random: rng).each_with_index do |node, id|
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    mode = opt[:mode] == 'mix' ? modes_for(node).sample(random: rng) : opt[:mode]
    helper, text = outline(node, mode, id, rng)
    taken << [loc.start_offset, loc.end_offset]
    helpers << "#{helper}\n" if helper
    edits << [loc.start_offset, loc.length, text]
    desc << "#{mode} line #{loc.start_line}: #{node.name}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  m = EMI.splice(m, [[EMI.helper_offset(src), 0, helpers.join]]) unless helpers.empty?
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "outline-#{opt[:mode]}")
  EMI.drive(opt, 'outline') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
