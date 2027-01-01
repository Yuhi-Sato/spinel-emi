# Insert a statement that never runs on the seed's input.
#
# For EMI (Equivalence Modulo Inputs), the guard usually depends on ARGV so Spinel cannot rule out the statement
# at compile time.
#
# Guards (--guard, default `if`; `mix` picks one per insertion):
#   if        `if ARGV.size > 99 then S end; `           (the original guard)
#   unless    `unless ARGV.size < 100 then S end; `
#   modifier  `(S) if ARGV.size > 99; `
#   while     `while ARGV.size > 99 do S; break end; `
#   case      `case ARGV.size when 99 then S end; `
#   and       `ARGV.size > 99 && (S); `
#   each      `ARGV.each { S }; `                         (a block that runs once per argument: never)
#   rescue    `begin; rescue StandardError; S; end; `    (a rescue body with nothing that can raise)
#   false     `if false then S end; `                     (statically dead; for comparison with folding)
#
# Payloads (--payload, default `classic`; `all` = classic + new):
#   classic   another-typed assignment to a local / ivar, `<<` of another-typed value, a call of a program method
#             with other-typed arguments
#   new       `x = nil`; a local / ivar set to an instance of a program class; `def` of an existing method name with
#             another return type; `include` / `prepend` / `extend` of a program or builtin module in a class body
#             (not where Spinel refuses a builtin one under the guard, see `refused_mixin?`);
#             `raise`, `return v`, `break v`, `next v`; calls with too few / too many arguments; more value kinds
#
# Run without arguments, the inserted code never runs, so Spinel's output must not change.
#
# ruby mutators/insert.rb --limit 200 --mutants 3 [--jobs 4] [--seed 1] [--guard if|...|mix] [--payload classic|new|all]
#                         [--spinel PATH] [--tests 'SPINEL_CHECKOUT/test/*.rb'] [--out out/insert]
require_relative '../lib/harness'

VALUES = ['nil', '"s"', '""', '7', '-1', '2.5', ':sym', '[1, 2]', '["a"]', '[]', '{}', '{ "k" => 1 }', 'true', '1..3',
          'Object.new', '"x\0y".b', '[nil]', '[1, "a"]'].freeze
MORE_VALUES = ['1 << 70', 'Float::NAN', '->(v) { v }', 'Struct.new(:a).new(1)', '[1, 2].each', '{ a: 1 }', '"é"',
               ':"a b"', '0.1r', '[[1]]', 'nil.to_a', '(1..)', '"s".freeze', 'Comparable', 'Integer', 'method(:puts)',
               'Class.new', 'StandardError.new("e")', '1.0 / 0', '-0.0'].freeze
GUARDS = {
  'if' => ->(s) { "if ARGV.size > 99 then #{s} end; " },
  'unless' => ->(s) { "unless ARGV.size < 100 then #{s} end; " },
  'modifier' => ->(s) { "(#{s}) if ARGV.size > 99; " },
  'while' => ->(s) { "while ARGV.size > 99 do #{s}; break end; " },
  'case' => ->(s) { "case ARGV.size when 99 then #{s} end; " },
  'and' => ->(s) { "ARGV.size > 99 && (#{s}); " },
  'each' => ->(s) { "ARGV.each { #{s} }; " },
  'rescue' => ->(s) { "begin; rescue StandardError; #{s}; end; " },
  'false' => ->(s) { "if false then #{s} end; " }
}.freeze
BUILTIN_MODULES = %w[Comparable Enumerable Kernel].freeze

# Whether Spinel refuses `stmt`, a mixin of a builtin module, under `guard` in a body of `kind` (:class or :module):
# a mixin that may not run has to be of a module the ancestry holds already (docs/limitations.md of Spinel), which
# leaves Kernel, included or extended. A refused mutant tests nothing. `if false` is decided at compile time, so
# nothing is refused under it.
def refused_mixin?(stmt, guard, kind)
  how, mod = stmt.split
  return false if guard == 'false' || !%w[include prepend extend].include?(how) || !BUILTIN_MODULES.include?(mod)
  return true if mod != 'Kernel' || how == 'prepend'
  how == 'extend' ? %w[modifier and].include?(guard) : kind == :module && %w[if unless].include?(guard)
end

class Sites < Prism::Visitor
  # Insertion points: before the last statement of each def body, block body, class / module body and the top level,
  # with the locals visible there.
  attr_reader :sites, :defs, :classes, :modules

  def initialize
    @sites = []
    @defs = [] # [name, req, max, in_class, class_name, :instance|:singleton]
    @classes = {} # name => [req, max] of initialize
    @modules = []
    @class_stack = []
    @kind_stack = []
    super
  end

  def visit_class_node(n)
    name = n.constant_path.slice
    @classes[name] ||= [0, 0]
    in_container(name, :class, n.body) { super }
  end

  def visit_module_node(n)
    name = n.constant_path.slice
    @modules << name
    in_container(name, :module, n.body) { super }
  end

  def in_container(name, kind, body)
    @class_stack.push(name)
    @kind_stack.push(kind)
    add_site(body, [], kind: kind, cls: name, singleton: false) if body.is_a?(Prism::StatementsNode) && !body.body.empty?
    yield
    @kind_stack.pop
    @class_stack.pop
  end

  def params_of(ps)
    names = []
    return names unless ps
    (ps.requireds + ps.optionals).each { |p| names << p.name.to_s if p.respond_to?(:name) && p.name }
    ps.keywords.each { |k| names << k.name.to_s }
    names
  end

  def visit_def_node(n)
    ps = n.parameters
    req = ps ? ps.requireds.size : 0
    opt = ps ? ps.optionals.size : 0
    rest = ps&.rest ? 99 : 0
    kw = ps && ps.keywords.any? { |k| k.is_a?(Prism::RequiredKeywordParameterNode) }
    unless kw
      @defs << [n.name.to_s, req, req + opt + rest, !@class_stack.empty?, @class_stack.last, n.receiver ? :singleton : :instance]
      @classes[@class_stack.last] = [req, req + opt + rest] if n.name == :initialize && @kind_stack.last == :class && !n.receiver
    end
    body = n.body
    if body.is_a?(Prism::StatementsNode) && !body.body.empty? && n.equal_loc.nil? # not an endless def
      add_site(body, params_of(ps), kind: :def, cls: @class_stack.last, singleton: !n.receiver.nil?)
    end
    @kind_stack.push(:def)
    super
    @kind_stack.pop
  end

  def visit_block_node(n)
    body = n.body
    if body.is_a?(Prism::StatementsNode) && !body.body.empty? && @kind_stack.last != :class && @kind_stack.last != :module
      ps = n.parameters.is_a?(Prism::BlockParametersNode) ? params_of(n.parameters.parameters) : []
      add_site(body, ps, kind: :block, cls: @class_stack.last, singleton: false, in_def: @kind_stack.include?(:def))
    end
    super
  end

  def visit_program_node(n)
    add_site(n.statements, [], kind: :top, cls: nil, singleton: false) unless n.statements.body.empty?
    super
  end

  def add_site(stmts, params, kind:, cls:, singleton:, in_def: kind == :def)
    body = stmts.body
    last = body.last
    locals = params.dup
    body[0...-1].each { |s| locals << s.name.to_s if s.is_a?(Prism::LocalVariableWriteNode) }
    @sites << { offset: last.location.start_offset, locals: locals.uniq, kind: kind, in_def: in_def, cls: cls,
                singleton: singleton, line: last.location.start_line }
  end
end

def classic_choices(s, v, src, rng, values)
  choices = []
  s[:locals].each { |l| choices << "#{l} = #{values.sample(random: rng)}" }
  s[:locals].each { |l| choices << "#{l} << #{values.sample(random: rng)}" }
  callable(s, v).each do |(name, req, max, *)|
    k = [req + rng.rand(2), [max, req + 2].min].min
    choices << "#{name}(#{Array.new(k) { values.sample(random: rng) }.join(', ')})"
  end
  ivars(s, src).each { |iv| choices << "@#{iv} = #{values.sample(random: rng)}" }
  choices
end

def callable(s, v)
  v.defs.select do |(name, _, _, in_class, cls, kind)|
    next false if name =~ /[=\[\]<>+\-*\/%!~&|^]/ || name == 'initialize' || name == 'method_missing'
    if in_class then kind == :instance && s[:in_def] && !s[:singleton] && cls == s[:cls]
    else true
    end
  end
end

def ivars(s, src)
  return [] unless s[:in_def] && s[:cls] && !s[:singleton]
  src.scan(/@([a-z_]\w*)\s*=/).flatten.uniq
end

def new_choices(s, v, src, rng)
  vals = VALUES + MORE_VALUES
  val = -> { vals.sample(random: rng) }
  choices = []
  instances = v.classes.map do |name, (req, max)|
    "#{name}.new(#{Array.new([req, max].min) { val.call }.join(', ')})"
  end
  s[:locals].each do |l|
    choices << "#{l} = nil"
    choices << "#{l} = #{MORE_VALUES.sample(random: rng)}"
    choices << "#{l} = #{instances.sample(random: rng)}" unless instances.empty?
  end
  ivars(s, src).each do |iv|
    choices << "@#{iv} = nil"
    choices << "@#{iv} = #{instances.sample(random: rng)}" unless instances.empty?
  end
  # Redefine a program method with another return type (same arity).
  v.defs.each do |(name, req, max, in_class, cls, kind)|
    next if name =~ /[=\[\]<>+\-*\/%!~&|^]/ || kind == :singleton
    next unless (!in_class && s[:kind] != :class && s[:kind] != :module) || (in_class && cls == s[:cls] && %i[class module].include?(s[:kind]))
    ps = Array.new([max, req + 1].min) { |i| i < req ? "a#{i}" : "a#{i} = nil" }.join(', ')
    choices << "def #{name}(#{ps}) = #{val.call}" unless name == 'initialize'
  end
  if %i[class module].include?(s[:kind])
    (v.modules - [s[:cls]] + BUILTIN_MODULES).each do |m|
      %w[include prepend extend].each { |how| choices << "#{how} #{m}" }
    end
    choices << "attr_accessor :#{%w[a value name size].sample(random: rng)}"
  end
  choices << "raise #{['"x"', 'ArgumentError', 'StopIteration'].sample(random: rng)}"
  choices << "return #{val.call}" if s[:in_def] || s[:kind] == :top
  if s[:kind] == :block
    choices << "break #{val.call}"
    choices << "next #{val.call}"
  end
  callable(s, v).each do |(name, req, max, *)|
    k = [req - 1, (max >= 99 ? req : max) + 1].reject(&:negative?).sample(random: rng)
    choices << "#{name}(#{Array.new(k) { val.call }.join(', ')})"
    choices << "#{name}(#{Array.new(req) { val.call }.join(', ')}) { |q| q }"
  end
  choices
end

def mutate(src, rng, n, opt)
  res = Prism.parse(src)
  return nil unless res.success?
  v = Sites.new
  res.value.accept(v)
  sites = v.sites
  sites = sites.select { |s| %i[def top].include?(s[:kind]) } if opt[:payload] == 'classic' # as before
  return nil if sites.empty?
  inserts = []
  n.times do
    s = sites.sample(random: rng)
    choices =
      case opt[:payload]
      when 'classic' then classic_choices(s, v, src, rng, VALUES)
      when 'new' then new_choices(s, v, src, rng)
      else classic_choices(s, v, src, rng, VALUES + MORE_VALUES) + new_choices(s, v, src, rng)
      end
    next if choices.empty?
    g = opt[:guard] == 'mix' ? GUARDS.keys.sample(random: rng) : opt[:guard]
    stmt = choices.sample(random: rng)
    stmt = choices.reject { |c| refused_mixin?(c, g, s[:kind]) }.sample(random: rng) if refused_mixin?(stmt, g, s[:kind])
    inserts << [s[:offset], 0, GUARDS.fetch(g).call(stmt)]
  end
  return nil if inserts.empty?
  [EMI.splice(src, inserts), inserts.map(&:last)]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, guard: 'if', payload: 'classic')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "insert-#{opt[:payload]}-#{opt[:guard]}")
  EMI.drive(opt, 'insert') { |src, rng, _ctx| mutate(src, rng, 1 + rng.rand(opt[:edits]), opt) }
end
