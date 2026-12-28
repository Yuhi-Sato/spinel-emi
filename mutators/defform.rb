# EMI by writing a definition another way: the same method of the same class, reached through another kind of definition.
#
# Spinel decides from the source which body a call runs, whether a method hands its block on, and which conversions and
# hooks (`to_ary`, `each`, `respond_to_missing?`) a class answers. Each form below leaves the same method behind:
#
#   module     `def m(a) S end`       ->  `module EmiM0; def m(a) S end; end; include EmiM0` (or `prepend`)
#   super      `def m(a) S end`       ->  the module, and `def m(...) = super` (or `def m(a) = super`) in the class
#   alias      `def m(a) S end`       ->  `def emi_d0(a) S end; alias m emi_d0` (or `alias_method`)
#   forward    `def m(a) S end`       ->  `def emi_d0(a) S end; private :emi_d0; def m(...) = emi_d0(...)`
#   block      `def m(a) S end`       ->  `define_method(:m) { |a| S }`
#   return     `def m(a) S end`       ->  `def m(a) return (S) end`, also for a top-level method
#   singleton  `def self.m(a) S end`  ->  `class << self; def m(a) S end; end`, `extend EmiM0`,
#                                         `define_singleton_method(:m) { |a| S }`
#   attr       `attr_accessor :a`     ->  `def a = @a; def a=(emi_v)...`
#
# Where the form shows (`instance_methods(false)`, a private method made public, an ancestor list), the check with
# CRuby drops the mutant. Sites are methods and attributes straight in a class or module body, unconditional there, and
# top-level methods (`return` only), without heredocs, `super`, `@@` or `__method__`. `block` leaves out methods that
# yield, and `initialize`, for which Spinel's `new` takes no arguments; `alias` leaves out `each`, which Spinel then does
# not count as Enumerable's. Both are errors that show at once, and would come again in every run.
#
# ruby mutators/defform.rb --limit 200 --mutants 3
#   [--mode mix|module|super|alias|forward|block|return|singleton|attr] [--jobs 4] [--seed 1] [--out out/defform]
require_relative '../lib/harness'

MODES = %w[module super alias forward block return singleton attr].freeze
ATTRS = %i[attr_reader attr_writer attr_accessor].freeze

class DefformSites < Prism::Visitor
  attr_reader :sites # [node, whether it stands in a class or module body]

  def initialize
    @sites = []
    super
  end

  def visit_program_node(n)
    n.statements.body.each { |s| @sites << [s, false] if s.is_a?(Prism::DefNode) }
    super
  end

  def visit_class_node(n) = body(n) { super }
  def visit_module_node(n) = body(n) { super }

  def body(n)
    n.body.body.each { |s| @sites << [s, true] if s.is_a?(Prism::DefNode) || attr?(s) } if n.body.is_a?(Prism::StatementsNode)
    yield
  end

  def attr?(s)
    s.is_a?(Prism::CallNode) && s.receiver.nil? && ATTRS.include?(s.name) &&
      s.arguments&.arguments.to_a.any? && s.arguments.arguments.all?(Prism::SymbolNode)
  end
end

# mode => the texts that can stand for the definition.
def forms(node, in_class, k)
  return { 'attr' => [attr_defs(node)] } if node.is_a?(Prism::CallNode)
  text = node.slice
  return {} if text.match?(/<<[~-]?["'`A-Z]|@@|\b__method__\b|\bsuper\b/)
  return {} unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
  name = node.name.to_s
  word = name.match?(/\A[[:alpha:]_]\w*[?!]?\z/)
  params = node.parameters&.slice.to_s
  body = node.body.is_a?(Prism::StatementsNode) ? node.body.slice : nil
  # a block sees no `yield` of its own, and `|...|` is no parameter list
  as_block = body && word && !text.match?(/\byield\b|\bblock_given\?/) && params != '...'
  out = Hash.new { |h, m| h[m] = [] }
  if node.receiver
    return out unless in_class
    plain = text.sub(/\Adef\s+self\s*\.\s*/, 'def ')
    out['singleton'] << "class << self; #{plain}\nend" << "module EmiM#{k}; #{plain}\nend; extend EmiM#{k}"
    out['singleton'] << "define_singleton_method(:#{name}) { |#{params}| #{body}\n}" if as_block
    return out
  end
  out['return'] << "def #{name}(#{params})\nreturn (#{body}\n)\nend" if body && word
  return out unless in_class
  mod = "module EmiM#{k}; #{text}\nend"
  out['module'] << "#{mod}; include EmiM#{k}" << "#{mod}; prepend EmiM#{k}"
  return out if !word || name == 'initialize'
  out['block'] << "define_method(:#{name}) { |#{params}| #{body}\n}" if as_block
  renamed = text.sub(/\Adef\s+#{Regexp.escape(name)}/, "def emi_d#{k}")
  out['alias'] << "#{renamed}\nalias #{name} emi_d#{k}" << "#{renamed}\nalias_method :#{name}, :emi_d#{k}" unless name == 'each'
  out['forward'] << "#{renamed}\nprivate :emi_d#{k}\ndef #{name}(...) = emi_d#{k}(...)"
  out['super'] << "#{mod}; include EmiM#{k}; def #{name}(...) = super"
  out['super'] << "#{mod}; include EmiM#{k}; def #{name}(#{params}) = super" unless params == '...'
  out
end

def attr_defs(node)
  names = node.arguments.arguments.map(&:unescaped)
  read = names.map { |a| "def #{a} = @#{a}" }
  write = names.map { |a| "def #{a}=(emi_v)\n@#{a} = emi_v\nend" }
  { attr_reader: read, attr_writer: write, attr_accessor: read + write }.fetch(node.name).join("\n")
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = DefformSites.new
  res.value.accept(v)
  sites = v.sites.select { |n, _| cov[n.location.start_line].to_i.positive? }
  # the kind of form first, so that `return`, which fits nearly every method, does not take them all
  kinds = Hash.new { |h, m| h[m] = [] }
  sites.each { |n, in_class| forms(n, in_class, 0).each_key { |m| kinds[m] << [n, in_class] if ['mix', m].include?(opt[:mode]) } }
  return nil if kinds.empty?
  taken = []
  edits = []
  desc = []
  (1 + rng.rand(opt[:edits])).times do |k|
    mode = kinds.keys.sample(random: rng)
    node, in_class = kinds[mode].sample(random: rng)
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    taken << [loc.start_offset, loc.end_offset]
    edits << [loc.start_offset, loc.length, forms(node, in_class, k)[mode].sample(random: rng)]
    desc << "#{mode} line #{loc.start_line}: #{node.slice.lines.first.strip[0, 80]}"
  end
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "defform-#{opt[:mode]}")
  EMI.drive(opt, 'defform') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
