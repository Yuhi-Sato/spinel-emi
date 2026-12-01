# EMI by live-code mutation (Hermes, Sun et al. OOPSLA 2016): insert semantics-preserving code into code that runs.
#
# Unlike dead code (insert.rb), these edits run, so they reach codegen and the runtime (boxing, GC, value
# representation), not only inference. Sites are statements that CRuby's line coverage says ran.
#
# Mutations (--mode ident|wrap|mix, default mix):
#   ident  before a statement, rewrite a visible local (or ivar) to an identity of itself:
#            `x = x`, `x = x.itself`, `x = [x][0]`, `x = (true_at_run_time ? x : nil)`, `x = { k: x }[:k]`,
#            `emi_t = x; x = emi_t`, `x = (x.is_a?(Integer) ? x + 0 : x)`, ...
#   wrap   wrap a statement S so that it still runs exactly once:
#            `if ARGV.size < 100 then S else <other-typed value> end`, `unless ARGV.size > 99 then S end`,
#            `begin S end`, `begin S ensure nil end`, `(ARGV.empty? ? (S) : nil)`,
#            `emi_n = 0; while emi_n < 1 do emi_n += 1; S end`, `1.times do S end`, `-> { S }.call`
#          (the loop / block / lambda forms only for a statement whose value is not used)
# The opaque condition (`ARGV.size < 100`, `ARGV.empty?`) is true at run time but not at compile time.
#
# ruby mutators/live.rb --limit 200 --mutants 4 [--mode mix] [--jobs 4] [--seed 1] [--out out/live]
require_relative '../lib/harness'

TRUE_CONDS = ['ARGV.size < 100', 'ARGV.empty?', '!ARGV.any?'].freeze
OTHER_VALUES = ['nil', '"s"', '7', '2.5', ':sym', '[1]', '{}', 'Object.new', 'true', '[]'].freeze

IDENTITIES = [
  ->(x, _r) { x },
  ->(x, _r) { "(#{x})" },
  ->(x, _r) { "#{x}.itself" },
  ->(x, r) { "(#{TRUE_CONDS.sample(random: r)} ? #{x} : nil)" },
  ->(x, r) { "(#{TRUE_CONDS.sample(random: r)} ? #{x} : #{OTHER_VALUES.sample(random: r)})" },
  ->(x, r) { "(#{x} if #{TRUE_CONDS.sample(random: r)})" },
  ->(x, _r) { "[#{x}][0]" },
  ->(x, _r) { "[#{x}].first" },
  ->(x, _r) { "[1, #{x}].last" },
  ->(x, _r) { "{ k: #{x} }[:k]" },
  ->(x, _r) { "{ k: #{x} }.fetch(:k)" },
  ->(x, _r) { "#{x}.then { |emi_v| emi_v }" },
  ->(x, _r) { "#{x}.tap { }" },
  ->(x, _r) { "begin; #{x}; end" },
  ->(x, _r) { "[#{x}].map { |emi_v| emi_v }[0]" },
  ->(x, _r) { "(#{x}.is_a?(Integer) ? #{x} + 0 : #{x})" },
  ->(x, _r) { "(#{x}.is_a?(Integer) ? #{x} * 1 : #{x})" },
  ->(x, _r) { "(#{x}.is_a?(Float) ? #{x} * 1.0 : #{x})" },
  ->(x, _r) { "(#{x}.nil? ? nil : #{x})" },
  ->(x, _r) { "(#{x}.equal?(#{x}) ? #{x} : nil)" },
  ->(x, _r) { "(#{x}.is_a?(Array) ? #{x}.itself : #{x})" },
  ->(x, _r) { "(#{x}.is_a?(String) ? #{x}.itself : #{x})" }
].freeze

class LiveSites < Prism::Visitor
  attr_reader :sites

  HARD = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze

  def initialize(cov, src)
    @cov = cov
    @src = src
    @scopes = [] # [{ hard:, vars: [] , ivars: bool }]
    @sites = []
    @no_site = 0
    @ivars_by_class = Hash.new { |h, k| h[k] = src.scan(/@([a-z_]\w*)\s*=/).flatten.uniq } # coarse
    @class_stack = []
    @def_depth = 0
    super()
  end

  def scope(hard, names = [])
    @scopes.push({ hard: hard, vars: names.dup })
    yield
  ensure
    @scopes.pop
  end

  def visible
    out = []
    @scopes.reverse_each do |s|
      out.concat(s[:vars])
      break if s[:hard]
    end
    out.uniq
  end

  def declare(name, depth)
    s = @scopes[-1 - depth]
    s[:vars] << name.to_s if s && !name.to_s.start_with?('_')
  end

  def param_names(ps)
    return [] unless ps
    names = []
    (ps.requireds + ps.optionals + ps.posts).each { |p| names << p.name.to_s if p.respond_to?(:name) && p.name }
    names << ps.rest.name.to_s if ps.rest.respond_to?(:name) && ps.rest.name
    ps.keywords.each { |k| names << k.name.to_s }
    names << ps.block.name.to_s if ps.block&.name
    names
  end

  def visit_program_node(n) = scope(true) { super }
  def visit_class_node(n) = with_class(n) { scope(true) { super } }
  def visit_module_node(n) = with_class(n) { scope(true) { super } }
  def visit_singleton_class_node(n) = scope(true) { super }

  def with_class(n)
    @class_stack.push(n.constant_path.slice)
    yield
  ensure
    @class_stack.pop
  end

  def visit_def_node(n)
    @def_depth += 1
    scope(true, param_names(n.parameters)) { super }
  ensure
    @def_depth -= 1
  end

  def visit_block_node(n)
    ps = n.parameters.is_a?(Prism::BlockParametersNode) ? param_names(n.parameters.parameters) : []
    scope(false, ps) { super }
  end

  def visit_lambda_node(n)
    ps = n.parameters.is_a?(Prism::BlockParametersNode) ? param_names(n.parameters.parameters) : []
    scope(false, ps) { super }
  end

  def visit_local_variable_write_node(n) = (super; declare(n.name, n.depth))
  def visit_local_variable_target_node(n) = (super; declare(n.name, n.depth))
  def visit_local_variable_operator_write_node(n) = (super; declare(n.name, n.depth))
  def visit_local_variable_or_write_node(n) = (super; declare(n.name, n.depth))
  def visit_local_variable_and_write_node(n) = (super; declare(n.name, n.depth))

  def visit_embedded_statements_node(n)
    @no_site += 1
    super
  ensure
    @no_site -= 1
  end

  def visit_statements_node(n)
    n.body.each_with_index do |s, i|
      if @no_site.zero? && (c = @cov[s.location.start_line]) && c > 0
        @sites << { start: s.location.start_offset, stop: s.location.end_offset, locals: visible,
                    ivars: @def_depth > 0 && !@class_stack.empty? ? @ivars_by_class[@class_stack.last] : [],
                    last: i == n.body.size - 1, text: @src.byteslice(s.location.start_offset, s.location.length),
                    line: s.location.start_line, node: s.class }
      end
      visit(s)
    end
  end
end

LOOPISH = /\b(break|next|redo|retry|return|yield|__method__|binding|block_given\?)\b|\bdef\b|\bsuper\b/

def wraps(site, rng)
  s = site[:text]
  cond = TRUE_CONDS.sample(random: rng)
  w = [
    ["if #{cond} then ", " else #{OTHER_VALUES.sample(random: rng)} end"],
    ["unless #{cond.sub('ARGV.size < 100', 'ARGV.size > 99').sub(/\A(ARGV\.empty\?|!ARGV\.any\?)\z/, 'ARGV.any?')} then ", ' end'],
    ['begin ', ' end'],
    ['begin; ', '; ensure; nil; end'],
    ["(#{cond} ? (", ') : nil)']
  ]
  w.pop if s =~ /\A(def|class|module)\b/ # (def ...) as a ternary operand is fine but noisy; skip
  if !site[:last] && s !~ LOOPISH && site[:node] != Prism::DefNode
    w << ['emi_n = 0; while emi_n < 1 do emi_n += 1; ', ' end']
    w << ['1.times do ', ' end']
    w << ['-> { ', ' }.call']
  end
  w.sample(random: rng)
end

def mutate(src, rng, ctx, opt)
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = LiveSites.new(cov, src)
  res.value.accept(v)
  sites = v.sites
  return nil if sites.empty?
  n = 1 + rng.rand(opt[:edits])
  picks = sites.sample(n, random: rng)
  inserts = [] # [offset, seq, text]; seq keeps the order of texts inserted at one offset
  wrapped = []
  desc = []
  picks.each do |site|
    mode = opt[:mode] == 'mix' ? %w[ident wrap].sample(random: rng) : opt[:mode]
    vars = site[:locals].map { |l| [l, l] } + site[:ivars].map { |iv| ["@#{iv}", "@#{iv}"] }
    mode = 'wrap' if mode == 'ident' && vars.empty?
    if mode == 'ident'
      x, = vars.sample(random: rng)
      t = if rng.rand < 0.15 then "emi_t = #{x}; #{x} = emi_t; "
          else "#{x} = #{IDENTITIES.sample(random: rng).call(x, rng)}; "
          end
      inserts << [site[:start], 1, t]
      desc << "ident line #{site[:line]}: #{t.strip}"
    else
      next if wrapped.any? { |a, b| site[:start] < b && site[:stop] > a } # no nested / overlapping wraps
      pre, post = wraps(site, rng)
      wrapped << [site[:start], site[:stop]]
      inserts << [site[:start], 0, pre] << [site[:stop], 0, post]
      desc << "wrap line #{site[:line]}: #{pre}…#{post}"
    end
  end
  return nil if inserts.empty?
  out = src.b.dup
  # descending offset; at one offset insert the ident (seq 1) first so the wrap prefix (seq 0) lands before it
  inserts.sort_by { |o, seq, _| [-o, -seq] }.each { |o, _, t| out.insert(o, t.b) }
  m = out.force_encoding('UTF-8')
  return nil unless Prism.parse(m).success?
  [m, desc]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix', mutants: 4)
  opt[:out] ||= File.join(EMI::ROOT, 'out', "live-#{opt[:mode]}")
  EMI.drive(opt, 'live') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
