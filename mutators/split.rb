# EMI by splitting a method in two (and, with --mode merge, by merging identical ones).
#
# Spinel infers one signature per method over the whole program, so a method that receives an Integer at one call
# and a String at another is compiled with a widened (boxed) parameter. Giving each group of calls its own copy of the
# method makes every copy see fewer types. The program prints the same; Spinel's inference and codegen take another
# path (the opposite direction of widen.rb, which makes types wider).
#
# split  pick a method defined once in the file (a name no built-in class has) that is called at two or more places
#        that ran, put a copy `name_emiN` right after the `def`, and call the copy from some of those places.
#
# merge  find methods of one class (or the top level) with the same parameters and body but different names, delete
#        all but one and call the survivor from every call of the others. The one signature now sees the types of
#        all of them (the same direction as widen.rb, made from the program's own code).
#
# ruby mutators/split.rb --limit 200 --mutants 4 [--mode split] [--jobs 4] [--seed 1] [--out out/split]
require_relative '../lib/harness'

PROBES = [1, 1.5, 'a', :a, [], {}, nil, true, 1..2, Object.new, Class.new, Comparable, Kernel, Struct.new(:a)].freeze
NAME = /\A[a-z_]\w*[?!]?\z/

def builtin_name?(name) = PROBES.any? { |o| o.respond_to?(name, true) }

class Collect < Prism::Visitor
  attr_reader :defs, :calls

  def initialize(cov)
    @cov = cov
    @defs = Hash.new { |h, k| h[k] = [] }
    @calls = Hash.new { |h, k| h[k] = [] }
    super()
  end

  def visit_def_node(n)
    @defs[n.name.to_s] << n if n.receiver.nil?
    super
  end

  def visit_call_node(n)
    if n.message_loc && n.name.to_s =~ NAME
      c = @cov[n.message_loc.start_line]
      @calls[n.name.to_s] << { loc: n.message_loc, ran: !c.nil? && c > 0 }
    end
    super
  end
end

def copy_name(name, k, src)
  base, suf = name =~ /[?!]\z/ ? [name[0..-2], name[-1]] : [name, '']
  c = "#{base}_emi#{k}#{suf}"
  src.include?(c) ? nil : c
end

def mutate_split(src, rng, ctx, opt)
  cov = ctx[:coverage] or return nil
  res = Prism.parse(src)
  return nil unless res.success?
  v = Collect.new(cov)
  res.value.accept(v)
  names = v.defs.select do |nm, ds|
    ds.size == 1 && nm =~ NAME && !builtin_name?(nm) && v.calls[nm].count { |c| c[:ran] } >= 2
  end.keys
  return nil if names.empty?
  edits = []
  desc = []
  names.sample(1 + rng.rand(opt[:edits]), random: rng).each_with_index do |nm, k|
    cn = copy_name(nm, k, src) or next
    d = v.defs[nm][0]
    ran = v.calls[nm].select { |c| c[:ran] }
    moved = ran.sample(1 + rng.rand(ran.size - 1), random: rng)
    text = src.byteslice(d.location.start_offset, d.location.length).b
    ro = d.name_loc.start_offset - d.location.start_offset
    text[ro, d.name_loc.length] = cn.b
    edits << [d.location.end_offset, 0, "\n#{text.force_encoding('UTF-8')}"]
    moved.each { |c| edits << [c[:loc].start_offset, c[:loc].length, cn] }
    desc << "split #{nm} -> #{cn} (#{moved.size} of #{ran.size} calls that ran)"
  end
  return nil if edits.empty?
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

# defs keyed by [enclosing scope, parameters and body text]; a group of two or more is a merge candidate
class Scopes < Prism::Visitor
  attr_reader :groups

  def initialize(src)
    @src = src
    @stack = [:top]
    @groups = Hash.new { |h, k| h[k] = [] }
    super()
  end

  def visit_class_node(n) = (@stack.push(n.location.start_offset); super; @stack.pop)
  def visit_module_node(n) = (@stack.push(n.location.start_offset); super; @stack.pop)

  def visit_def_node(n)
    if n.receiver.nil?
      t = @src.byteslice(n.location.start_offset, n.location.length)
      sig = t.byteslice((n.name_loc.end_offset - n.location.start_offset)..)
      @groups[[@stack.last, sig]] << n
    end
    super
  end
end

def mutate_merge(src, rng, ctx, opt)
  res = Prism.parse(src)
  return nil unless res.success?
  sc = Scopes.new(src)
  res.value.accept(sc)
  v = Collect.new(ctx[:coverage] || {})
  res.value.accept(v)
  groups = sc.groups.values.select do |g|
    g.size >= 2 && g.map { |d| d.name.to_s }.uniq.size == g.size &&
      g.all? { |d| d.name.to_s =~ NAME && !builtin_name?(d.name.to_s) && v.defs[d.name.to_s].size == 1 }
  end
  return nil if groups.empty?
  g = groups.sample(random: rng)
  keep = g.sample(random: rng)
  edits = []
  (g - [keep]).each do |d|
    edits << [d.location.start_offset, d.location.length, '']
    v.calls[d.name.to_s].each { |c| edits << [c[:loc].start_offset, c[:loc].length, keep.name.to_s] }
  end
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, ["merge #{g.map { |d| d.name.to_s }.join(', ')} into #{keep.name}"]]
end

def mutate(src, rng, ctx, opt)
  opt[:mode] == 'merge' ? mutate_merge(src, rng, ctx, opt) : mutate_split(src, rng, ctx, opt)
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'split', mutants: 4)
  opt[:out] ||= File.join(EMI::ROOT, 'out', "split-#{opt[:mode]}")
  EMI.drive(opt, 'split') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
