# EMI by another class: give an object a class that answers the same, one step away from the one it had.
#
# Spinel gives every class a number and a C struct, and decides from them which method a call reaches, what `self.class`
# answers and whose class-level ivars and constants are read. These edits move the class and leave its behaviour:
#
#   own      `o = C.new(a)`           ->  `o = C.new(a); def o.emi_own = 0`, an object with a singleton class
#   child    `C.new(a)`               ->  `EmiS.new(a)`, with `class EmiS < C; end` after C; half of the time EmiS also
#                                         answers C's name (`def self.name = "C"`)
#   parent   `class C < P; S; T end`  ->  `class EmiP < P; S; T end; class C < EmiP; end`
#   half     `class C < P; S; T end`  ->  `class EmiP < P; S; end; class C < EmiP; T end`
#   between  `class C < P; S; T end`  ->  `class EmiP < P; end; class C < EmiP; S; T end`
#
# `own` takes a local that the program assigns once, since Spinel refuses a singleton method on an object it cannot
# trace to one `new`. The others take the first `class C` of the program. A program that shows the difference (its
# `superclass`, `inherited`, `name` or a class-level ivar) prints something else in CRuby, and the check drops the
# mutant. Sites are on lines that CRuby's line coverage says ran.
#
# ruby mutators/inherit.rb --limit 200 --mutants 3 [--mode mix|own|child|parent|half|between] [--jobs 4]
#   [--seed 1] [--out out/inherit]
require_relative '../lib/harness'

MODES = %w[own child parent half between].freeze

class InheritSites < Prism::Visitor
  attr_reader :classes, :news, :assigned

  def initialize(cov)
    @cov = cov
    @classes = {} # name => its first ClassNode
    @news = []    # `C.new(...)` calls that ran
    @assigned = Hash.new { |h, k| h[k] = [] }
    super()
  end

  def visit_class_node(n)
    @classes[n.constant_path.name] ||= n if n.constant_path.is_a?(Prism::ConstantReadNode)
    super
  end

  def visit_call_node(n)
    @news << n if n.name == :new && n.receiver.is_a?(Prism::ConstantReadNode) && ran?(n)
    super
  end

  def visit_local_variable_write_node(n)
    @assigned[n.name] << n
    super
  end

  # Any other way to give a local a value counts as one more assignment.
  %i[local_variable_target local_variable_operator_write local_variable_or_write local_variable_and_write
     required_parameter optional_parameter].each do |kind|
    define_method(:"visit_#{kind}_node") do |n|
      @assigned[n.name] << n
      super(n)
    end
  end

  def ran?(n) = @cov[n.location.start_line].to_i.positive?
end

# [[description, edits], ...]: every way to make the edit `mode`
def rewrites(mode, v)
  return own(v) if mode == 'own'
  return children(v) if mode == 'child'
  v.classes.values.select { |n| v.ran?(n) }.flat_map { |n| parents(mode, n) }
end

def own(v)
  v.assigned.values.select(&:one?).flatten.filter_map do |w|
    next unless w.is_a?(Prism::LocalVariableWriteNode) && v.news.include?(w.value) && v.classes[w.value.receiver.name]
    ["#{w.name} = #{w.value.receiver.name}.new", [[w.location.end_offset, 0, "; def #{w.name}.emi_own = 0"]]]
  end
end

def children(v)
  v.news.flat_map do |n|
    name = n.receiver.name
    node = v.classes[name]
    next [] unless node && node.location.end_offset < n.location.start_offset
    named = "def self.name = #{name.to_s.inspect}; "
    ['', named].map do |body|
      ["#{name}.new#{' with its name' unless body.empty?}",
       [[node.location.end_offset, 0, "; class EmiS < #{name}; #{body}end"],
        [n.receiver.location.start_offset, n.receiver.location.length, 'EmiS']]]
    end
  end
end

def parents(mode, node)
  name = node.constant_path.slice
  from = node.location.start_offset
  sup = node.superclass
  head = [from, (sup || node.constant_path).location.end_offset - from]
  above = "class EmiP#{" < #{sup.slice}" if sup}"
  case mode
  when 'between' then [[name, [[*head, "#{above}; end; class #{name} < EmiP"]]]]
  when 'parent'
    node.body ? [[name, [[*head, above], [node.location.end_offset, 0, "; class #{name} < EmiP; end"]]]] : []
  else
    return [] unless node.body.is_a?(Prism::StatementsNode)
    node.body.body[..-2].map do |s|
      ["#{name} after line #{s.location.end_line}",
       [[*head, above], [s.location.end_offset, 0, "\nend; class #{name} < EmiP\n"]]]
    end
  end
end

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = InheritSites.new(cov)
  res.value.accept(v)
  ways = (opt[:mode] == 'mix' ? MODES : [opt[:mode]]).to_h { |m| [m, rewrites(m, v)] }.reject { |_, l| l.empty? }
  mode = ways.keys.sample(random: rng)
  return nil unless mode
  what, edits = ways[mode].sample(random: rng)
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, ["#{mode}: #{what}"]]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "inherit-#{opt[:mode]}")
  EMI.drive(opt, 'inherit') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
