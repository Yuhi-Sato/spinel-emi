# Metamorphic testing by consistent renaming: rename one local variable, method or class of the seed everywhere it
# occurs, to a name that is fresh in the program. CRuby checks that the output is unchanged; then Spinel's must be too.
#
# Spinel turns Ruby names into C identifiers (locals, methods, classes, ivars, symbols). The new names are chosen to
# collide with C: keywords (`int`, `struct`, `default`), libc and macro names (`main`, `errno`, `printf`, `NULL`,
# `EOF`, `FILE`), the runtime's own prefixes (`sp_int`, `lv_x`, `SpInt`), plus very long and non-ASCII names.
# Insertion and deletion never change a name, so these collisions are out of their reach.
#
# Kinds (--kind local|method|class|mix, default mix):
#   local   a local of one def body or of the top level (parameters included, keyword parameters excluded)
#   method  a method the program defines once, with its calls (skipped when the name also appears as a Symbol or
#           String, since `send` / `method` / `respond_to?` may name it)
#   class   a class or module the program defines, with its references (CRuby's output often names classes, so many
#           mutants are rejected by the meaning check)
#
# ruby mutators/rename.rb --limit 300 --mutants 4 [--kind mix] [--jobs 4] [--seed 1] [--out out/rename]
require_relative '../lib/harness'

C_LOCALS = %w[int char long short double float auto register static extern volatile signed unsigned struct union enum
              typedef const goto switch default sizeof void inline restrict main errno stdout stderr stdin printf
              malloc free exit abort memcpy strlen argc argv sp_int sp_str sp_obj lv_x lv_self self_ result ret tmp
              _t0 v0 obj_ val val0 ü]
LONG = 'x' * 200
C_METHODS = %w[main printf malloc free memcpy strlen abort signal int char struct default sp_int sp_str_new sp_obj_new
               lv_x fn0 _m ü]
C_CLASSES = %w[Main FILE NULL EOF Int Char Struct0 SpInt Sp_obj VALUE Fixnum2 Ü Object2 Lv]
RESERVED = %w[alias and begin break case class def defined do else elsif end ensure false for if in module next nil not
              or redo rescue retry return self super then true undef unless until when while yield].freeze

LOCAL_NODES = [Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
               Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableAndWriteNode].freeze
PARAM_NODES = [Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode,
               Prism::BlockParameterNode, Prism::KeywordRestParameterNode].freeze

class Names < Prism::Visitor
  attr_reader :scopes, :defs, :calls, :classes, :consts

  def initialize
    @scopes = [] # [scope_node, {name => [locs]}, has_keyword_param_names]
    @stack = []
    @defs = Hash.new { |h, k| h[k] = [] } # method name => [name_loc]
    @calls = Hash.new { |h, k| h[k] = [] } # method name => [message_loc]
    @classes = [] # names the program defines
    @consts = Hash.new { |h, k| h[k] = [] } # constant name => [loc of the name]
    super
  end

  def scope(n)
    @stack.push([n, Hash.new { |h, k| h[k] = [] }, []])
    yield
    @scopes << @stack.pop
  end

  def visit_program_node(n) = scope(n) { super }
  def visit_def_node(n)
    @defs[n.name.to_s] << n.name_loc
    scope(n) { super }
  end
  def visit_class_node(n)
    @classes << n.constant_path.slice if n.constant_path.is_a?(Prism::ConstantReadNode)
    scope(n) { super }
  end
  def visit_module_node(n)
    @classes << n.constant_path.slice if n.constant_path.is_a?(Prism::ConstantReadNode)
    scope(n) { super }
  end
  def visit_singleton_class_node(n) = scope(n) { super }

  def local(name, loc)
    @stack.last[1][name.to_s] << loc unless @stack.empty?
  end

  # Locals of blocks inside a def belong to the def's scope here (depth is not followed): a rename of a name that a
  # block also binds renames both, which is still consistent.
  LOCAL_NODES.each do |k|
    define_method("visit_#{k.name.split('::').last.gsub(/(?<!^)([A-Z])/, '_\1').downcase}") do |n|
      local(n.name, n.respond_to?(:name_loc) ? n.name_loc : n.location)
      super(n)
    end
  end

  PARAM_NODES.each do |k|
    define_method("visit_#{k.name.split('::').last.gsub(/(?<!^)([A-Z])/, '_\1').downcase}") do |n|
      local(n.name, n.respond_to?(:name_loc) && n.name_loc ? n.name_loc : n.location) if n.name
      super(n)
    end
  end

  def visit_keyword_parameter_node(n)
    @stack.last[2] << n.name.to_s
    super
  end

  def visit_required_keyword_parameter_node(n)
    @stack.last[2] << n.name.to_s
    super
  end

  def visit_optional_keyword_parameter_node(n)
    @stack.last[2] << n.name.to_s
    super
  end

  def visit_call_node(n)
    @calls[n.name.to_s] << n.message_loc if n.message_loc
    super
  end

  def visit_constant_read_node(n)
    @consts[n.name.to_s] << n.location
    super
  end

  def visit_constant_path_node(n)
    @consts[n.name.to_s] << n.name_loc if n.respond_to?(:name_loc) && n.name_loc
    super
  end

  def visit_constant_write_node(n)
    @consts[n.name.to_s] << n.name_loc
    super
  end
end

def fresh(cands, src, rng)
  words = src.scan(/[[:alpha:]_][[:alnum:]_]*/).to_h { |w| [w, true] }
  pool = cands.reject { |c| words[c] || RESERVED.include?(c) }
  pool.sample(random: rng)
end

def rename_local(src, v, rng)
  choices = []
  v.scopes.each do |(node, names, kw)|
    names.each do |name, locs|
      next if kw.include?(name) || name.start_with?('_') || name =~ /\A_\d\z/ || name == 'it'
      next if locs.size < 2
      choices << [node, name, locs]
    end
  end
  return nil if choices.empty?
  _, name, locs = choices.sample(random: rng)
  to = rng.rand < 0.1 ? "#{LONG}#{rng.rand(10)}" : fresh(C_LOCALS, src, rng)
  return nil unless to
  [locs.uniq(&:start_offset).map { |l| [l.start_offset, l.length, to] }, "local #{name} -> #{to[0, 40]}"]
end

def rename_method(src, v, rng)
  choices = v.defs.select do |name, locs|
    locs.size == 1 && name =~ /\A[a-z_][a-z0-9_]*[?!]?\z/ && name != 'initialize' && name !~ /\A(method_missing|respond_to_missing\?|to_s|inspect|each|<=>|==|hash|eql\?|call|coerce|to_[a-z]+)\z/ &&
      src !~ /[:"']#{Regexp.escape(name)}(?![\w?!=])/ && !v.calls[name].empty?
  end.keys
  return nil if choices.empty?
  name = choices.sample(random: rng)
  suffix = name[/[?!]\z/].to_s
  base = fresh(C_METHODS, src, rng)
  return nil unless base
  to = base + suffix
  locs = (v.defs[name] + v.calls[name]).uniq(&:start_offset)
  # a call's message_loc of `foo=` / operator forms is not the bare name; keep only exact matches
  locs = locs.select { |l| src.byteslice(l.start_offset, l.length) == name }
  [locs.map { |l| [l.start_offset, l.length, to] }, "method #{name} -> #{to}"]
end

def rename_class(src, v, rng)
  choices = v.classes.uniq.select { |c| v.consts[c].size >= 2 && !Object.const_defined?(c) }
  return nil if choices.empty?
  name = choices.sample(random: rng)
  to = (C_CLASSES.reject { |c| src.include?(c) || Object.const_defined?(c) }).sample(random: rng)
  return nil unless to
  locs = v.consts[name].uniq(&:start_offset).select { |l| src.byteslice(l.start_offset, l.length) == name }
  [locs.map { |l| [l.start_offset, l.length, to] }, "class #{name} -> #{to}"]
end

def mutate(src, rng, opt)
  res = Prism.parse(src)
  return nil unless res.success?
  v = Names.new
  res.value.accept(v)
  kinds = opt[:kind] == 'mix' ? %w[local local method class].shuffle(random: rng) : [opt[:kind]]
  kinds.each do |k|
    r = send("rename_#{k}", src, v, rng)
    next unless r
    edits, desc = r
    m = EMI.splice(src, edits)
    next unless Prism.parse(m).success?
    return [m, [desc]]
  end
  nil
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mutants: 4, kind: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "rename-#{opt[:kind]}")
  EMI.drive(opt, 'rename') { |src, rng, _ctx| mutate(src, rng, opt) }
end
