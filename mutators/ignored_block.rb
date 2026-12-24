# EMI by blocks nobody calls: give a block to a call that ran and does not use one.
#
# In Ruby every method takes a block and most ignore it, so the program prints the same. Spinel picks a call's lowering
# partly by whether it has a block, and types the call from what the block's `break` could answer.
#
#   empty    `x.m(a) { }`
#   value    `x.m(a) { |emi_b| emi_b }`
#   break    `x.m(a) { |*| break 9 }`     (a break that never runs, of another type)
#   nil      `x.m(a, &nil)`               (no block, written as a block argument)
#
# Sites are calls without a block, on lines that CRuby's line coverage says ran: `x.m`, `x.m(a)`, `x&.m` and `m(a)`. A
# call that does use the block (`x.each`, `a.sum`) mostly prints something else, and the check with CRuby drops it.
#
# ruby mutators/ignored_block.rb --limit 200 --mutants 3 [--mode mix|empty|value|break|nil] [--jobs 4] [--seed 1]
#   [--out out/ignored_block]
require_relative '../lib/harness'

BLOCKS = { 'empty' => ' { }', 'value' => ' { |emi_b| emi_b }', 'break' => ' { |*| break 9 }' }.freeze
MODES = [*BLOCKS.keys, 'nil'].freeze

class BlocklessCalls < Prism::Visitor
  attr_reader :sites

  def initialize(cov)
    @cov = cov
    @sites = []
    super()
  end

  def visit_call_node(n)
    @sites << n if takes_block?(n) && @cov[n.location.start_line].to_i.positive?
    super
  end

  # Whether ` { }` right after the call would be its block: not after `x.m a` (it would be `a`'s), an operator or `x[i]`.
  def takes_block?(node)
    return false if node.block || node.attribute_write?
    return node.closing_loc&.slice == ')' if node.arguments || node.receiver.nil?
    !node.call_operator_loc.nil?
  end
end

# [offset, length, replacement] of the block given to `node`.
def block_edit(node, mode)
  return [node.location.end_offset, 0, BLOCKS.fetch(mode)] unless mode == 'nil'
  return [node.closing_loc.start_offset, 0, node.arguments ? ', &nil' : '&nil'] if node.closing_loc
  [node.location.end_offset, 0, '(&nil)']
end

def mutate(src, rng, ctx, opt)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = BlocklessCalls.new(cov)
  res.value.accept(v)
  return nil if v.sites.empty?
  edits = []
  desc = []
  v.sites.sample(1 + rng.rand(opt[:edits]), random: rng).each do |node|
    mode = opt[:mode] == 'mix' ? MODES.sample(random: rng) : opt[:mode]
    edits << block_edit(node, mode)
    desc << "#{mode} line #{node.location.start_line}: #{node.name}"
  end
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "ignored_block-#{opt[:mode]}")
  EMI.drive(opt, 'ignored_block') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
