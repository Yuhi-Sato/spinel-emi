# EMI by a call that must fail: in front of a call that ran, make the same call wrongly and rescue what it raises.
#
#   `x.m(a)`  ->  `(begin; x.m(a, 9, 9, 9, 9); puts "emi: no error"; rescue StandardError, NotImplementedError; end; x.m(a))`
#
# CRuby checks the number and the kind of arguments of every call. Spinel does so in the code it emits per method and
# receiver, so a check can be missing: the call then answers something, and the program goes on with it. The mutant
# prints a line where nothing was raised, wherever its value goes. Which exception was raised is not compared.
#
#   more     too many arguments: `x.m(a, 9, 9, 9, 9)`, or `nil`s
#   splat    too many, through a splat: `x.m(a, *[9, 9, 9, 9])`
#   keyword  a keyword the method does not take: `x.m(a, emi_k: 1)`
#   fewer    the last argument left out
#   type     the first argument of another kind: `Object.new`, `nil`, `:emi`
#   frozen   a destructive method on a frozen copy: `x.dup.freeze.m(a)`
#
# Where CRuby does take the call, it prints the line too, and the check with CRuby drops the mutant. Sites are calls on
# lines that CRuby's line coverage says ran, whose receiver and arguments are variables and literals (they are evaluated
# twice), except calls that declare and calls that take anything.
#
# ruby mutators/failcall.rb --limit 200 --mutants 3 [--mode mix|more|splat|keyword|fewer|type|frozen] [--jobs 4]
#   [--seed 1] [--out out/failcall]
require_relative '../lib/harness'

SKIP_NAMES = %i[send __send__ public_send method public_method instance_method lambda proc raise loop catch throw at_exit
                instance_eval instance_exec class_eval class_exec module_eval module_exec
                instance_variable_get instance_variable_set const_get const_set
                include prepend extend define define_method define_singleton_method alias_method undef_method
                remove_method attr attr_reader attr_writer attr_accessor private public protected module_function
                private_constant public_constant private_class_method public_class_method using refine
                exit exit! abort sleep fork exec system call yield resume].freeze
# built-in methods that take any number of arguments, or any kind
ANY_COUNT = %i[puts print p pp push append unshift prepend concat format printf values_at dig union difference
               intersection merge merge! update product zip delete tr].freeze
ANY_KIND = %i[puts print p pp push append unshift prepend << == != === eql? equal? ! <=> include? member? key? has_key?
              value? has_value? key index rindex find_index count delete store fetch dig slice except values_at
              is_a? kind_of? instance_of? respond_to? assoc rassoc write].freeze
DESTRUCTIVE = %i[<< push append unshift prepend concat insert store replace clear delete delete_at delete_if keep_if
                 shift pop update fill setbyte force_encoding compare_by_identity].freeze
PURE = [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::IntegerNode, Prism::FloatNode,
        Prism::StringNode, Prism::SymbolNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode,
        Prism::HashNode, Prism::AssocNode, Prism::RangeNode].freeze
MODES = %w[more splat keyword fewer type frozen].freeze

def named?(node) = node.name.match?(/\A[[:alpha:]_]/)

class FailSites < Prism::Visitor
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
    return false if SKIP_NAMES.include?(n.name) || %i[[]= =~].include?(n.name)
    return false if n.slice.match?(/<<[~-]?["'`A-Z]/) # a heredoc's text is outside the call
    return false unless pure?(n.receiver) && n.arguments&.arguments.to_a.all? { |a| pure?(a) }
    n.block.nil? || (n.block.is_a?(Prism::BlockNode) && !n.block.slice.match?(/\b(?:break|return)\b/))
  end

  def pure?(node) = PURE.include?(node.class) && node.compact_child_nodes.all? { |c| pure?(c) }
end

# `node` written with other arguments (and another receiver).
def call_with(node, args, recv = node.receiver.slice)
  return "#{recv}[#{args.join(', ')}]" if node.name == :[]
  return "#{recv} #{node.name} #{args[0]}" unless named?(node)
  "#{recv}.#{node.name}(#{args.join(', ')})#{" #{node.block.slice}" if node.block}"
end

# The wrong calls of each mode: {mode => [text, ...]}.
def wrong_calls(node)
  args = node.arguments&.arguments.to_a.map(&:slice)
  calls = {}
  if named?(node) || node.name == :[]
    unless ANY_COUNT.include?(node.name)
      calls['more'] = [call_with(node, args + %w[9 9 9 9]), call_with(node, args + %w[nil nil nil nil])]
      calls['splat'] = [call_with(node, args + ['*[9, 9, 9, 9]'])]
      calls['fewer'] = [call_with(node, args[0..-2])] unless args.empty?
    end
    calls['keyword'] = [call_with(node, args + ['emi_k: 1'])] if named?(node) && !ANY_KIND.include?(node.name)
  end
  unless args.empty? || ANY_KIND.include?(node.name)
    calls['type'] = %w[Object.new nil :emi].map { |x| call_with(node, [x, *args[1..]]) }
  end
  if node.name.end_with?('!') || DESTRUCTIVE.include?(node.name)
    calls['frozen'] = [call_with(node, args, "#{node.receiver.slice}.dup.freeze")]
  end
  calls
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = FailSites.new(cov)
  res.value.accept(v)
  sites = v.sites.map { |n| [n, wrong_calls(n)] }
  sites.each { |_, calls| calls.select! { |mode, _| mode == opt[:mode] } } unless opt[:mode] == 'mix'
  sites.reject! { |_, calls| calls.empty? }
  taken = []
  edits = []
  desc = []
  sites.sample(1 + rng.rand(opt[:edits]), random: rng).each do |node, calls|
    loc = node.location
    next if taken.any? { |a, b| loc.start_offset < b && loc.end_offset > a }
    mode = calls.keys.sample(random: rng)
    wrong = calls[mode].sample(random: rng)
    taken << [loc.start_offset, loc.end_offset]
    edits << [loc.start_offset, loc.length,
              "(begin; #{wrong}; puts \"emi: no error\"; rescue StandardError, NotImplementedError; end; #{node.slice})"]
    desc << "#{mode} line #{loc.start_line}: #{wrong.lines.first.strip[0, 80]}"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "failcall-#{opt[:mode]}")
  EMI.drive(opt, 'failcall') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
