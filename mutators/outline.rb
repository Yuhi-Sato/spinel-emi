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
# Sites are calls with a receiver (named calls, `x[i]`, operators) on lines that CRuby's line coverage says ran. Left
# alone: a constant or `x.class` as the receiver (it would make the helper hold a class), calls that declare or read
# the caller's frame, blocks with `break`, `**` (Spinel folds a literal power into a Bignum, and documents that another
# overflows) and `lazy` (Spinel refuses a lazy chain that leaves its expression).
#
# ruby mutators/outline.rb --limit 200 --mutants 3 [--mode mix|def|kw|rest|forward|lambda|obj|block] [--jobs 4]
#   [--seed 1] [--out out/outline]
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

# Where helpers go: after the comments at the top, which may be magic.
def helper_offset(src) = src.b[/\A(?:[ \t]*(?:#[^\n]*)?\n)*/n].bytesize

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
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
  m = EMI.splice(m, [[helper_offset(src), 0, helpers.join]]) unless helpers.empty?
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "outline-#{opt[:mode]}")
  EMI.drive(opt, 'outline') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
