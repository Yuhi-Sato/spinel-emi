# Delete a random subset of the code that CRuby's line coverage says never ran.
#
# EMI by deletion (Orion, Le et al. PLDI 2014). Run the seed once with line coverage. On the same empty input,
# deleting unexecuted code should leave the output unchanged.
#
# Deleting code removes evidence for Spinel's whole-program type inference (fewer writes, fewer call sites, fewer
# methods), so locals and parameters get narrower types and different C. That is the opposite direction from the
# insertion in insert.rb.
#
# Candidates (all lines of the node have count 0 or are not code):
#   stmt   a statement of a StatementsNode (method / block / branch / class body)
#   def    a whole `def` whose body never ran (the method was defined but never called)
#   arm    an `else`, `when`, `in` or `rescue` clause that never ran (the whole clause, keyword included)
# Candidates that the Spinel build of the seed reaches are dropped (one probe build per seed, see spinel_dead).
# Each mutant keeps each candidate with probability p, p drawn from P per mutant; nested picks collapse into the outer.
#
# Seeds without dead code are skipped before they are built, so --limit can be large (about 1 seed in 7 of Spinel's
# tests has some).
#
# ruby mutators/delete.rb --limit 2000 --mutants 4 [--jobs 4] [--seed 1] [--out out/delete]
require_relative '../lib/harness'

P = [0.2, 0.5, 1.0].freeze

class DeadNodes < Prism::Visitor
  attr_reader :cands

  def initialize(cov)
    @cov = cov
    @cands = [] # [start_offset, end_offset, kind, line, probe_offset]
    super()
  end

  def dead?(node)
    loc = node.location
    counts = (loc.start_line..loc.end_line).map { |l| @cov[l] }
    counts.any? { |c| c == 0 } && counts.none? { |c| c && c > 0 }
  end

  def add(node, kind, probe, loc = node.location)
    @cands << [loc.start_offset, loc.end_offset, kind, loc.start_line, probe]
  end

  def visit_statements_node(n)
    n.body.each { |s| add(s, :stmt, s.location.start_offset) if dead?(s) }
    super
  end

  def visit_def_node(n)
    if n.body && !n.body.is_a?(Prism::BeginNode) && dead?(n.body) && n.location.start_line != n.body.location.start_line
      add(n, :def, n.body.location.start_offset)
    end
    super
  end

  def visit_else_node(n)
    # `else` of if / case / begin: delete from `else` up to (not including) `end`
    if n.statements && dead?(n.statements) && n.end_keyword_loc
      @cands << [n.else_keyword_loc.start_offset, n.end_keyword_loc.start_offset, :arm, n.location.start_line,
                 n.statements.location.start_offset]
    end
    super
  end

  def visit_case_node(n)
    clause_arms(n.conditions, n.else_clause)
    super
  end

  def visit_case_match_node(n)
    clause_arms(n.conditions, n.else_clause)
    super
  end

  # A `when` / `in` clause runs to the start of the next clause (or `else` / `end`).
  def clause_arms(conds, else_clause)
    return if conds.size < 2 # keep at least one clause
    conds.each_with_index do |c, i|
      next unless c.statements && dead?(c.statements)
      # The pattern / condition line itself is evaluated (count > 0) for `when` clauses that are tested, so look only
      # at the body.
      nxt = conds[i + 1]&.location&.start_offset || else_clause&.location&.start_offset
      next unless nxt
      @cands << [c.location.start_offset, nxt, :arm, c.location.start_line, c.statements.location.start_offset]
    end
  end

  def visit_rescue_node(n)
    if n.statements && dead?(n.statements)
      fin = n.subsequent&.location&.start_offset || n.statements.location.end_offset
      @cands << [n.location.start_offset, fin, :arm, n.location.start_line, n.statements.location.start_offset]
    end
    super
  end
end

def candidates(src, ctx)
  ctx[:dead] ||= begin
    cov = ctx[:coverage]
    res = cov && Prism.parse(src)
    if res&.success?
      v = DeadNodes.new(cov)
      res.value.accept(v)
      v.cands.uniq
    else
      []
    end
  end
end

# Drop the candidates the Spinel build of the seed does reach: Spinel answers some programs differently from CRuby
# by design (a refused Bignum slot raising RangeError, NotImplementedError for an unsupported form), so code dead
# under CRuby can run under Spinel, and deleting it is not meaning-preserving there. One probe build per seed prints
# a marker at the start of each candidate.
def spinel_dead(src, ctx)
  ctx[:spinel_dead] ||= begin
    cands = candidates(src, ctx)
    probes = cands.map { |c| c[4] }.uniq
    ins = probes.each_with_index.map { |o, i| [o, 0, "$stderr.print(\"\\nEMI_PROBE_#{i}_\\n\"); "] }
    r = EMI.spinel_run(EMI.splice(src, ins), ctx[:dir], 'probe', ctx[:opt])
    if r
      hit = r.join.scan(/EMI_PROBE_(\d+)_/).flatten.map(&:to_i).uniq.map { |i| probes[i] }
      cands.reject { |c| hit.include?(c[4]) }
    else
      []
    end
  end
end

def mutate(src, rng, ctx)
  cands = spinel_dead(src, ctx)
  return nil if cands.empty?
  p = P.sample(random: rng)
  picked = cands.select { rng.rand < p }
  picked = [cands.sample(random: rng)] if picked.empty?
  # drop picks nested in (or overlapping) an earlier, wider pick
  picked = picked.sort_by { |s, e, *| [s, -e] }
  kept = []
  picked.each { |c| kept << c unless kept.any? { |k| c[0] < k[1] && c[1] > k[0] } }
  edits = kept.map { |s, e, *| [s, e - s, ''] }
  m = EMI.splice(src, edits)
  # An empty `when` / `rescue` list or a dangling keyword: fall back to `nil` in place of the deleted text.
  unless Prism.parse(m).success?
    m = EMI.splice(src, kept.map { |s, e, k, *| [s, e - s, k == :stmt || k == :def ? 'nil' : ''] })
    return nil unless Prism.parse(m).success?
  end
  [m, kept.map { |s, e, k, line, _| "#{k} line #{line}: #{src.byteslice(s, e - s).lines.first.strip[0, 80]}#{src.byteslice(s, e - s).lines.size > 1 ? " (+#{src.byteslice(s, e - s).lines.size - 1} lines)" : ''}" }]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mutants: 4)
  opt[:out] ||= File.join(EMI::ROOT, 'out', 'delete')
  EMI.drive(opt, 'delete', prefilter: ->(src, ctx) { !candidates(src, ctx).empty? }) { |src, rng, ctx| mutate(src, rng, ctx) }
end
