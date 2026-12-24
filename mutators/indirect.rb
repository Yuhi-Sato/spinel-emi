# EMI by indirect calls: call the same method on the same receiver with the same arguments, but not by writing its name
# after a dot.
#
# Spinel resolves a call written as `x.m(a)` where it stands. A send, or a call through a Method object, is lowered
# along paths of its own, which must evaluate the receiver, the arguments and the block as the plain call does.
#
#   send     the name as a literal:           `x.public_send(:m, a)`, also `send` and `__send__`
#   name     the name picked at run time:     `x.public_send([:m, :itself][ARGV.size], a)`,
#            `x.public_send((ARGV.empty? ? :m : :itself), a)`
#   method   through a Method object:         `x.method(:m).call(a)`
#
# Sites are calls with a receiver on lines that CRuby's line coverage says ran: named calls (`x.m(a) { }`, `x.m a`,
# `x&.m`), indexing (`x[i]`) and operators (`x + y`, `-x`). `new`, methods that read the caller's frame, and calls that
# declare (`K.include(M)`, `Data.define(:a)`), which Spinel takes only as written, are left alone.
#
# ruby mutators/indirect.rb --limit 200 --mutants 3 [--mode mix|send|name|method] [--jobs 4] [--seed 1]
#   [--out out/indirect]
require_relative '../lib/harness'

SKIP_NAMES = %i[new send __send__ public_send method binding block_given? local_variables __method__ lambda proc
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                include prepend extend define define_method define_singleton_method alias_method undef_method
                remove_method attr attr_reader attr_writer attr_accessor private public protected module_function
                private_constant public_constant private_class_method public_class_method].freeze
SENDS = %w[public_send send __send__].freeze

class CallSites < Prism::Visitor
  attr_reader :sites

  def initialize(cov)
    @cov = cov
    @sites = []
    super()
  end

  def visit_call_node(n)
    @sites << n if n.receiver && n.message_loc && !n.attribute_write? && !SKIP_NAMES.include?(n.name) && ran?(n)
    super
  end

  def ran?(node) = @cov[node.location.start_line].to_i.positive?
end

# The callee that replaces the name, and the argument it takes before the call's own (nil: none).
def indirect(name, mode, safe_nav, rng)
  sym = name.inspect
  case mode
  when 'send' then [SENDS.sample(random: rng), sym]
  when 'name'
    [SENDS.sample(random: rng), ["[#{sym}, :itself][ARGV.size]", "(ARGV.empty? ? #{sym} : :itself)"].sample(random: rng)]
  when 'method' then ["method(#{sym})#{safe_nav ? '&' : ''}.call", nil]
  else raise ArgumentError, "unknown --mode #{mode}"
  end
end

# [offset, length, replacement] edits that make the call `node` an indirect one.
def edits_for(node, mode, rng)
  callee, first = indirect(node.name, mode, node.safe_navigation?, rng)
  msg = node.message_loc
  start = node.location.start_offset
  stop = node.location.end_offset
  given = node.arguments || node.block.is_a?(Prism::BlockArgumentNode)
  first_arg = first && given ? "#{first}, " : first.to_s
  if node.call_operator_loc # x.m, x.m(a), x.m a
    return [[msg.start_offset, msg.length, callee], [node.opening_loc.end_offset, 0, first_arg]] if node.opening_loc
    return [[msg.start_offset, msg.length, "#{callee}(#{first})"]] unless given
    [[msg.start_offset, msg.length, first ? "#{callee} #{first}," : callee]]
  elsif node.name == :[]
    return nil unless node.opening_loc && node.closing_loc
    [[node.opening_loc.start_offset, node.opening_loc.length, ".#{callee}(#{first_arg}"],
     [node.closing_loc.start_offset, node.closing_loc.length, ')']]
  elsif node.arguments # x + y
    [[start, 0, '('], [msg.start_offset, msg.length, ").#{callee}(#{first_arg}"], [stop, 0, ')']]
  else # -x, !x
    [[msg.start_offset, msg.length, '('], [stop, 0, ").#{callee}(#{first})"]]
  end
end

def mutate(src, rng, ctx, opt)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = CallSites.new(cov)
  res.value.accept(v)
  taken = []
  edits = []
  desc = []
  v.sites.sample(1 + rng.rand(opt[:edits]), random: rng).each do |node|
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    mode = opt[:mode] == 'mix' ? %w[send name method].sample(random: rng) : opt[:mode]
    es = edits_for(node, mode, rng) or next
    taken << [loc.start_offset, loc.end_offset]
    edits.concat(es)
    desc << "#{mode} line #{loc.start_line}: #{node.name}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "indirect-#{opt[:mode]}")
  EMI.drive(opt, 'indirect') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
