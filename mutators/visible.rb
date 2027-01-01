# EMI by visibility: change who may call a method, where no call minds, or add a call that the visibility must stop.
#
#   declare  `def m(a) S end`  ->  `private def m(a) S end`, `protected def ...`, `def m(a) S end; private :m; public :m`
#   probe    `C.new(a)`        ->  `(begin; EmiV.new(a).m; puts "emi: m ran"; rescue NoMethodError; end; C.new(a))`, with
#                                  `class EmiV < C; private :m; end` after the class (or `protected`, or a child that
#                                  defines `m` itself)
#
# A `declare` keeps its meaning when every call of `m` has an implicit receiver, or when Ruby makes the call itself and
# does not ask (`to_s` in an interpolation, `==` in `include?`); otherwise CRuby prints something else and the check drops
# the mutant.
#
# A `probe` never prints in CRuby. It reaches `m` in the ways that ask for the visibility: `x.m`, `x&.m`, `&:m`,
# `public_send`, `public_method`, `respond_to?`, an operator written as one (`x + nil`), and the syntax and the builtins
# that first ask whether the object answers (`deconstruct` and `deconstruct_keys` in a pattern, `succ` in a Range). Half of
# the time the receiver is read out of a mixed Array, which makes Spinel dispatch the call at run time. Half of the picks
# are operators, where the class has any.
#
# Sites are on lines that CRuby's line coverage says ran.
#
# ruby mutators/visible.rb --limit 200 --mutants 3 [--mode mix|declare|probe] [--jobs 4] [--seed 1] [--out out/visible]
require_relative '../lib/harness'

MODES = %w[declare probe].freeze
INFIX = %i[+ - * / % ** << >> & | ^ < <= > >= <=> == === =~].freeze
HOOKS = { deconstruct: '(case %s; in [*]; true; else; false; end)',
          deconstruct_keys: '(case %s; in { **emi_r }; true; else; false; end)',
          succ: '(emi_x = %s; (emi_x..emi_x).to_a; true)' }.freeze
# Always private, or called by Ruby and by the probes themselves.
SKIP = %i[initialize initialize_copy initialize_dup initialize_clone respond_to_missing? respond_to? method_missing
          object_id __send__ __id__ instance_eval instance_exec send public_send public_method class].freeze

class VisibleSites < Prism::Visitor
  attr_reader :defs, :news, :names, :classes

  def initialize(cov)
    @cov = cov
    @defs = []    # the instance methods that stand as a statement of a class or module body
    @news = []    # `C.new(...)` without a block
    @names = Hash.new { |h, k| h[k] = [] } # class name => the instance methods and readers its body makes
    @classes = {} # class name => its first node, for the classes of the program's top level
    super()
  end

  def visit_program_node(n)
    n.statements.body.each do |s|
      next unless s.is_a?(Prism::ClassNode) && s.constant_path.is_a?(Prism::ConstantReadNode)
      @classes[s.constant_path.name] ||= s
    end
    super
  end

  def visit_class_node(n)
    body(n)
    super
  end

  def visit_module_node(n)
    body(n)
    super
  end

  def visit_call_node(n)
    @news << n if n.name == :new && n.receiver.is_a?(Prism::ConstantReadNode) && n.block.nil? && ran?(n) && !heredoc?(n)
    super
  end

  private

  def body(n)
    return unless n.body.is_a?(Prism::StatementsNode)
    first = n.is_a?(Prism::ClassNode) && @classes[n.constant_path.slice.to_sym].equal?(n)
    n.body.body.each do |s|
      if s.is_a?(Prism::DefNode) && s.receiver.nil? && !SKIP.include?(s.name)
        @names[n.constant_path.slice.to_sym] << s.name if first
        @defs << s if ran?(s) && !heredoc?(s)
      elsif first && s.is_a?(Prism::CallNode) && s.receiver.nil? && %i[attr_reader attr_accessor].include?(s.name)
        s.arguments&.arguments.to_a.grep(Prism::SymbolNode).each { |a| @names[n.constant_path.slice.to_sym] << a.unescaped.to_sym }
      end
    end
  end

  def ran?(n) = @cov[n.location.start_line].to_i.positive?
  def heredoc?(n) = n.slice.include?('<<~') || n.slice.include?('<<-')
end

def declare(v, rng)
  d = v.defs.sample(random: rng) or return nil
  at, stop, m = d.location.start_offset, d.location.end_offset, d.name.inspect
  word = %w[private protected].sample(random: rng)
  edits, text =
    case rng.rand(4)
    when 0 then [[[at, 0, "#{word} "]], "#{word} def"]
    when 1 then [[[stop, 0, "; #{word} #{m}"]], "#{word} #{m}"]
    when 2 then [[[stop, 0, "; #{word} #{m}; public #{m}"]], "#{word} #{m}; public #{m}"]
    else [[[at, 0, "#{word} def #{d.name}(*) = :emi_decoy; public; "]], "#{word} decoy; public"]
    end
  [edits, d, "#{d.name} -> #{text}"]
end

# The ways to reach `m` on `x` that must fail or answer false: each is true when the call went through.
def ways(m, x)
  return [format(HOOKS[m], x)] if HOOKS.key?(m)
  named = ["(#{x}.public_send(#{m.inspect}); true)", "(#{x}.public_method(#{m.inspect}); true)", "#{x}.respond_to?(#{m.inspect})",
           "([#{x}].each(&#{m.inspect}); true)"]
  return named.first(3) + ["((#{x}) #{m} nil; true)"] * 3 if INFIX.include?(m)
  return named unless m.match?(/\A[a-z_]\w*[?!]?\z/)
  named + ["(#{x}.#{m}; true)", "(#{x}&.#{m}; true)"]
end

def probe(v, rng)
  sites = v.news.select do |n|
    c = v.classes[n.receiver.name]
    c && c.location.end_offset <= n.location.start_offset && v.names.key?(n.receiver.name)
  end
  n = sites.sample(random: rng) or return nil
  c, parent = n.receiver.name, v.classes[n.receiver.name].location
  special = v.names[c] & INFIX
  m = (special.any? && rng.rand(2).zero? ? special : v.names[c]).sample(random: rng)
  word = %w[private protected].sample(random: rng)
  own = rng.rand(3).zero? && v.defs.find do |d|
    d.name == m && d.location.start_offset.between?(parent.start_offset, parent.end_offset)
  end
  child = "class EmiV < #{c}; #{word} #{own ? own.slice : m.inspect}; end"
  args = n.arguments ? "(#{n.arguments.slice})" : ''
  x = "EmiV.new#{args}"
  x = "[#{x}, 5][ARGV.size]" if rng.rand(2).zero?
  way = ways(m, x).sample(random: rng)
  text = "(begin; puts \"emi: #{m} ran\" if #{way}; rescue NoMethodError, NameError, TypeError; end; #{n.slice})"
  [[[parent.end_offset, 0, "\n#{child}"], [n.location.start_offset, n.location.length, text]], n, "#{word} #{m}: #{way}"]
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = VisibleSites.new(cov)
  res.value.accept(v)
  (opt[:mode] == 'mix' ? MODES.shuffle(random: rng) : [opt[:mode]]).each do |mode|
    edits, node, note = send(mode, v, rng)
    next unless edits
    m = EMI.splice(src, edits)
    next unless Prism.parse(m).success?
    return [m, ["#{mode} line #{node.location.start_line}: #{note.lines.first.strip[0, 140]}"]]
  end
  nil
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "visible-#{opt[:mode]}")
  EMI.drive(opt, 'visible') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
