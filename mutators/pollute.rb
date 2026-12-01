# Name pollution: append classes that are never instantiated, whose methods share names with built-in methods
# (`=~`, `==`, `each`, `to_s`, `[]`, `+`, ...) or with methods the seed calls.
#
# CRuby never calls these methods, so the output does not change. Spinel resolves calls over the whole program, partly
# by method name: a user-defined `each` or `=~` anywhere can change how every `x.each` or `x =~ y` is compiled, even on
# values of built-in types.
#
# Each mutant appends 1..--edits classes, each with 1..4 methods. A method takes the arity of the name (or of a call
# to it in the seed) and returns a value of another type than the built-in one.
#
# ruby mutators/pollute.rb --limit 300 --mutants 3 [--edits 2] [--names builtin|seed|mix] [--jobs 4] [--seed 1] [--out out/pollute]
require_relative '../lib/harness'

# name => arity (-1: takes *args); a block-taking name gets `&blk` too.
BUILTIN_NAMES = {
  '=~' => 1, '==' => 1, '!=' => 1, '===' => 1, '<=>' => 1, 'eql?' => 1, 'hash' => 0, 'equal?' => 1,
  '+' => 1, '-' => 1, '*' => 1, '/' => 1, '%' => 1, '<<' => 1, '<' => 1, '>' => 1, '-@' => 0, '!' => 0,
  '[]' => 1, '[]=' => 2, 'call' => -1, 'to_proc' => 0, 'coerce' => 1,
  'to_s' => 0, 'inspect' => 0, 'to_i' => 0, 'to_f' => 0, 'to_a' => 0, 'to_h' => 0, 'to_sym' => 0, 'to_str' => 0,
  'to_ary' => 0, 'size' => 0, 'length' => 0, 'empty?' => 0, 'nil?' => 0, 'first' => 0, 'last' => 0,
  'each' => 0, 'map' => 0, 'select' => 0, 'each_with_index' => 0, 'times' => 0, 'upto' => 1, 'inject' => -1,
  'push' => -1, 'pop' => 0, 'join' => -1, 'key?' => 1, 'fetch' => -1, 'include?' => 1, 'succ' => 0, 'match' => 1,
  'sub' => 2, 'gsub' => 2, 'split' => -1, 'freeze' => 0, 'dup' => 0, 'min' => 0, 'max' => 0, 'sum' => 0
}.freeze
BLOCK_NAMES = %w[each map select each_with_index times upto inject sub gsub].freeze
# Hooks CRuby calls on its own, and names whose definition anywhere changes what CRuby does.
NEVER = %w[initialize initialize_copy method_missing respond_to? respond_to_missing? inherited included extended
           prepended method_added singleton_method_added const_missing class new allocate send __send__ object_id
           instance_variable_get instance_variable_set binding].freeze
RETURNS = ['nil', '"emi"', '2.5', ':emi', '[]', '{}', '-1', 'true', 'Object.new', '[nil, 1]'].freeze

# Names the seed calls with a receiver or an operator, with the arity of one call.
def seed_names(src)
  names = {}
  Prism.parse(src).value.breadth_first_search do |n|
    next false unless n.is_a?(Prism::CallNode) && n.receiver && n.name.to_s.match?(/\A[^A-Z]/)
    names[n.name.to_s] ||= n.arguments ? n.arguments.arguments.size : 0
    false
  end
  names
end

def method_def(name, arity, rng)
  params =
    case arity
    when -1 then ['*emi_a']
    else Array.new(arity) { |i| "emi_#{i}" }
    end
  params << '&emi_b' if BLOCK_NAMES.include?(name)
  head = params.empty? ? "def #{name}" : "def #{name}(#{params.join(', ')})"
  "  #{head}\n    #{RETURNS.sample(random: rng)}\n  end\n"
end

def mutate(src, rng, opt)
  res = Prism.parse(src)
  return nil unless res.success?
  pool =
    case opt[:names]
    when 'builtin' then BUILTIN_NAMES
    when 'seed' then seed_names(src)
    else BUILTIN_NAMES.merge(seed_names(src))
    end
  pool = pool.reject { |k, _| NEVER.include?(k) }
  return nil if pool.empty?
  desc = []
  code = +"\n"
  (1 + rng.rand(opt[:edits])).times do |ci|
    picks = pool.to_a.sample(1 + rng.rand(4), random: rng)
    cls = "EmiPollute#{ci}"
    code << "class #{cls}\n" << picks.map { |n, a| method_def(n, a, rng) }.join << "end\n"
    desc << "#{cls}: #{picks.map(&:first).join(' ')}"
  end
  # before __END__, if any
  at = res.data_loc ? res.data_loc.start_offset : src.bytesize
  pre = src.byteslice(0, at)
  pre += "\n" unless pre.end_with?("\n")
  m = pre + code + src.byteslice(at..)
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, names: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "pollute-#{opt[:names]}")
  EMI.drive(opt, 'pollute') { |src, rng, _ctx| mutate(src, rng, opt) }
end
