# EMI by implicit conversion: hand a call that ran an object that converts to its argument, in place of the argument.
#
# CRuby's built-in methods take an object with `to_int`, `to_str`, `to_ary` or `to_hash` where they take an Integer, a
# String, an Array or a Hash, and `&` takes one with `to_proc`. Spinel picks the C of a call from the types of its
# arguments, so each of these is a path of its own, with a conversion that must run once and at its place:
#
#   int   `x.first(2)`       ->  `x.first(EmiInt.new(2))`
#   str   `x.join(",")`      ->  `x.join(EmiStr.new(","))`
#   ary   `x.zip([1])`       ->  `x.zip(EmiAry.new([1]))`
#   hash  `x.merge({ a: 1 })` ->  `x.merge(EmiHash.new({ a: 1 }))`
#   proc  `x.map(&:to_s)`    ->  `x.map(&EmiPrc.new((:to_s).to_proc))`
#   sub   `x.join(",")`      ->  `x.join(EmiS.new(","))`, with `class EmiS < String`; also Array and Hash
#
# Where the call does not convert (`x == "a"`, `h["k"]`, `p 1`), the check with CRuby drops the mutant. Sites are
# arguments of calls with a receiver on lines that CRuby's line coverage says ran: literals, `&` arguments, and
# variables handed to a method that takes an Integer, a String, an Array or a Hash there.
#
# ruby mutators/convert.rb --limit 200 --mutants 3 [--mode mix|int|str|ary|hash|proc|sub] [--jobs 4]
#   [--seed 1] [--out out/convert]
require_relative '../lib/harness'

MODES = %w[int str ary hash proc sub].freeze
HELPERS = {
  'EmiInt' => 'class EmiInt; def initialize(v) = (@v = v); def to_int = @v; end',
  'EmiStr' => 'class EmiStr; def initialize(v) = (@v = v); def to_str = @v; end',
  'EmiAry' => 'class EmiAry; def initialize(v) = (@v = v); def to_ary = @v; end',
  'EmiHash' => 'class EmiHash; def initialize(v) = (@v = v); def to_hash = @v; end',
  'EmiPrc' => 'class EmiPrc; def initialize(v) = (@v = v); def to_proc = @v; end',
  'EmiS' => 'class EmiS < String; end',
  'EmiA' => 'class EmiA < Array; end',
  'EmiH' => 'class EmiH < Hash; end'
}.freeze
# Methods whose arguments convert, by the kind they convert to: the only ones where a variable is a site.
TAKES = {
  'int' => %i[first last take drop at fetch rotate center ljust rjust each_slice each_cons cycle min max dig insert
              delete_at slice round floor ceil truncate digits step upto times byteslice getbyte values_at combination
              permutation flatten fill * << >>],
  'str' => %i[+ include? start_with? end_with? index rindex sub gsub join split tr delete count squeeze concat insert
              replace partition],
  'ary' => %i[+ - & | concat zip product replace union difference intersection intersect? <=>],
  'hash' => %i[merge merge! update replace]
}.freeze
# Calls that declare or change self, and those that answer about the object they are given.
SKIP_NAMES = %i[send __send__ public_send method public_method instance_method raise loop catch throw
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                instance_variable_get instance_variable_set const_get const_set include prepend extend define
                define_method define_singleton_method alias_method undef_method remove_method
                == != === equal? eql? spawn system exec].freeze

class ConvertSites < Prism::Visitor
  attr_reader :sites # [mode, node to replace, class of the object, text of its value]

  def initialize(cov)
    @cov = cov
    @sites = []
    super()
  end

  def visit_call_node(n)
    call(n) if n.receiver && !SKIP_NAMES.include?(n.name) && @cov[n.location.start_line].to_i.positive?
    super
  end

  def call(n)
    n.arguments&.arguments.to_a.each { |a| argument(n.name, a) }
    return unless n.block.is_a?(Prism::BlockArgumentNode) && n.block.expression
    @sites << ['proc', n.block.expression, 'EmiPrc', "(#{n.block.expression.slice}).to_proc"]
  end

  def argument(name, a)
    text = a.slice
    return if text.match?(/<<[~-]?["'`A-Z]/) # a heredoc's text is outside the argument
    case a
    when Prism::IntegerNode then @sites << ['int', a, 'EmiInt', text]
    when Prism::StringNode, Prism::InterpolatedStringNode then @sites << ['str', a, 'EmiStr', text] << ['sub', a, 'EmiS', text]
    when Prism::ArrayNode then @sites << ['ary', a, 'EmiAry', text] << ['sub', a, 'EmiA', text]
    when Prism::HashNode then @sites << ['hash', a, 'EmiHash', text] << ['sub', a, 'EmiH', text]
    when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
      TAKES.each do |mode, names|
        @sites << [mode, a, { 'int' => 'EmiInt', 'str' => 'EmiStr', 'ary' => 'EmiAry', 'hash' => 'EmiHash' }[mode], text] if names.include?(name)
      end
    end
  end
end

# `EmiH.new` takes a default, not the pairs.
def converted(helper, text) = helper == 'EmiH' ? "EmiH.new.merge!(#{text})" : "#{helper}.new(#{text})"

# After the leading comments (magic comments keep their place), where the helper classes go.
def head(src) = src.b[/\A(?:[ \t]*(?:#[^\n]*)?\n)*/n].bytesize

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = ConvertSites.new(cov)
  res.value.accept(v)
  kinds = v.sites.group_by(&:first)
  kinds.select! { |m, _| m == opt[:mode] } unless opt[:mode] == 'mix'
  return nil if kinds.empty?
  taken = []
  edits = []
  desc = []
  helpers = []
  (1 + rng.rand(opt[:edits])).times do
    mode, node, helper, text = kinds[kinds.keys.sample(random: rng)].sample(random: rng)
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    taken << [loc.start_offset, loc.end_offset]
    edits << [loc.start_offset, loc.length, converted(helper, text)]
    helpers |= [helper]
    desc << "#{mode} line #{loc.start_line}: #{node.slice.lines.first.strip[0, 80]}"
  end
  edits << [head(src), 0, helpers.map { |h| "#{HELPERS[h]}\n" }.join]
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "convert-#{opt[:mode]}")
  EMI.drive(opt, 'convert') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
