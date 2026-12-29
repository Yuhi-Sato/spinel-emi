# EMI by another signature: write the parameters of a method that ran another way, so that every call still fits.
#
# Spinel plans a call from the callee's parameter list, and the calls Ruby makes by itself (`==` in `include?`, `===` in
# `case`, `eql?` in a Hash, `coerce`, `included`, ...) each find and call the method at a place of their own, which may
# look for the plain signature only.
#
#   opt    `def m(a, b)`  ->  `def m(a = nil, b = nil)`, or `def m(a, b = raise(ArgumentError))`
#   rest   `def m(a, b)`  ->  `def m(*emi_r); a, b = emi_r; ...`, or the same with `emi_r[0]` or `emi_r.fetch(0)`
#   post   `def m(a, b)`  ->  `def m(*, a, b)`, `def m(*emi_r, a, b)` or `def m(emi_o = 1, a, b)`
#   extra  `def m(a, b)`  ->  one more that no call gives: `*`, `emi_o = 1`, `emi_k: 1` or `**emi_k`
#   copy   `def m(a, b)`  ->  `def m(emi_a, emi_b); a = emi_a; b = emi_b; ...`
#   kw     `def m(a, b)`  ->  `def m(a:, b:)`, `def m(a: nil, b: nil)` or `def m(**emi_k); a = emi_k[:a]; ...`, and
#                             `m(1, 2)` -> `m(a: 1, b: 2)` at every call of the name
#
# Sites are methods whose parameters are all required (a block parameter stays), written in parentheses, on lines that
# CRuby's line coverage says ran. Half of the picks are among the methods Ruby calls by itself (HOOKS), if there are
# any. `kw` needs a name with one definition, no Symbol of that name and no `super` in the program, and calls that all
# give plain arguments. Where a program shows the signature (`arity`, `parameters`, a wrong call it rescues), the check
# with CRuby drops the mutant.
#
# ruby mutators/sigform.rb --limit 200 --mutants 3 [--mode mix|opt|rest|post|extra|copy|kw] [--jobs 4]
#   [--seed 1] [--out out/sigform]
require_relative '../lib/harness'

HOOKS = %i[== === =~ != eql? equal? <=> [] []= + - * / % << coerce initialize initialize_copy initialize_dup
           initialize_clone method_missing respond_to_missing? const_missing inherited included extended prepended
           method_added singleton_method_added method_removed method_undefined append_features prepend_features
           extend_object deconstruct_keys exception write call each_pair].freeze
OTHER_ARGS = [Prism::SplatNode, Prism::KeywordHashNode, Prism::ForwardingArgumentsNode].freeze
MODES = %w[opt rest post extra copy kw].freeze

class SigformSites < Prism::Visitor
  attr_reader :sites, :defs, :calls, :symbols, :supers

  def initialize(cov)
    @cov = cov
    @sites = []
    @defs = Hash.new(0)
    @calls = Hash.new { |h, k| h[k] = [] }
    @symbols = []
    @supers = 0
    super()
  end

  def visit_def_node(n)
    @defs[n.name] += 1
    @sites << n if @cov[n.location.start_line].to_i.positive? && site?(n)
    super
  end

  def visit_call_node(n)
    @calls[n.name] << n
    super
  end

  def visit_symbol_node(n)
    @symbols << n.unescaped.to_sym
    super
  end

  def visit_super_node(n)
    @supers += 1
    super
  end

  def visit_forwarding_super_node(n)
    @supers += 1
    super
  end

  def site?(n)
    ps = n.parameters
    return false unless ps && n.lparen_loc && n.rparen_loc
    ps.requireds.any? && ps.requireds.all?(Prism::RequiredParameterNode) && ps.keyword_rest.nil? && ps.rest.nil? &&
      [ps.optionals, ps.posts, ps.keywords].all?(&:empty?)
  end

  # Can every call of this method be found and take keywords?
  def keywords?(n)
    calls = @calls[n.name]
    size = n.parameters.requireds.size
    @defs[n.name] == 1 && @supers.zero? && !@symbols.include?(n.name) && n.name.match?(/\A[a-z_]\w*[?!]?\z/) &&
      !HOOKS.include?(n.name) && calls.any? && calls.all? do |c|
        args = c.arguments&.arguments.to_a
        args.size == size && args.none? { |a| OTHER_ARGS.include?(a.class) }
      end
  end
end

# [parameters, what the body starts with or nil], the ways to write the parameters `names` in `mode`
def signatures(names, mode)
  each = ->(sep = '; ', &b) { names.each_with_index.map(&b).join(sep) }
  case mode
  when 'opt'
    [[names.map { |x| "#{x} = nil" }, nil], [[*names[0..-2], "#{names[-1]} = raise(ArgumentError)"], nil]]
  when 'rest'
    [[['*emi_r'], "#{names.join(', ')}#{',' if names.size == 1} = emi_r"],
     [['*emi_r'], each.call { |x, i| "#{x} = emi_r[#{i}]" }], [['*emi_r'], each.call { |x, i| "#{x} = emi_r.fetch(#{i})" }]]
  when 'post' then ['*', '*emi_r', 'emi_o = 1'].map { |x| [[x, *names], nil] }
  when 'extra' then ['*', 'emi_o = 1', 'emi_k: 1', '**emi_k'].map { |x| [[*names, x], nil] }
  when 'copy' then [[names.map { |x| "emi_#{x}" }, each.call { |x, _| "#{x} = emi_#{x}" }]]
  when 'kw'
    [[names.map { |x| "#{x}:" }, nil], [names.map { |x| "#{x}: nil" }, nil],
     [['**emi_k'], each.call { |x, _| "#{x} = emi_k[:#{x}]" }]]
  else raise ArgumentError, "unknown --mode #{mode}"
  end
end

# The edits that give the method `node` another signature in `mode`, and the new parameter list.
def sigform(node, mode, calls, rng)
  names = node.parameters.requireds.map { |x| x.name.to_s }
  ways = signatures(names, mode)
  ways = ways.reject { |_, start| start } if node.equal_loc # `def m(a) = E` has no place for a statement
  list, start = ways.sample(random: rng)
  return nil unless list
  from = node.lparen_loc.end_offset
  text = [*list, *node.parameters.block&.slice].join(', ')
  edits = [[from, node.rparen_loc.start_offset - from, text]]
  edits << [node.rparen_loc.end_offset, 0, "; #{start}; "] if start
  if mode == 'kw'
    calls.each { |c| c.arguments.arguments.each_with_index { |a, i| edits << [a.location.start_offset, 0, "#{names[i]}: "] } }
  end
  [edits, text]
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = SigformSites.new(cov)
  res.value.accept(v)
  modes = lambda do |n|
    l = v.keywords?(n) ? MODES : MODES - %w[kw]
    l -= %w[copy] if n.equal_loc
    opt[:mode] == 'mix' ? l : l & [opt[:mode]]
  end
  sites = v.sites.reject { |n| modes.call(n).empty? }
  edits = []
  desc = []
  (1 + rng.rand(opt[:edits])).times do
    hooks = sites.select { |n| HOOKS.include?(n.name) }
    node = (hooks.any? && rng.rand(2).zero? ? hooks : sites).sample(random: rng)
    break unless node
    sites.delete(node)
    mode = modes.call(node).sample(random: rng)
    more, text = sigform(node, mode, v.calls[node.name], rng)
    next unless more
    edits.concat(more)
    desc << "#{mode} line #{node.location.start_line}: #{node.name}(#{text})"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "sigform-#{opt[:mode]}")
  EMI.drive(opt, 'sigform') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
