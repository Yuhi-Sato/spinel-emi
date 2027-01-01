# Shared driver for the mutators (mutators/*.rb).
#
# For each seed (one of Spinel's own tests): build it with Spinel, check its output matches `.expected`, then ask the
# mutator for mutants. A mutant is kept only when CRuby prints the same as for the seed (so the mutation preserves
# meaning on this input); then any change in Spinel's output (or a failed build / crash / hang) is a bug candidate.
# With `--gc-stress yes`, a build that answers right is run once more under Spinel's GC stress and must answer the same.
#
# A mutator is a block: (src, rng, ctx) -> [mutant_src, [edit descriptions]] or nil.
# ctx[:coverage] lazily gives CRuby line coverage of the seed ({line_number => count}, nil for non-code lines).
require 'prism'
require 'open3'
require 'fileutils'
require 'json'
require 'rbconfig'

Encoding.default_external = 'UTF-8'

module EMI
  # This checkout. A run writes to ROOT/out/<tool> unless --out names another place.
  ROOT = File.expand_path('..', __dir__)
  RUBY = ['ruby', '--enable-frozen-string-literal'].freeze
  SKIP_SRC = /ARGV|require|__FILE__|__LINE__|\$0|caller|STDIN|gets|backtrace|source_location|__method__|ObjectSpace|GC\.|Coverage|TracePoint|binding|local_variables|RUBY_ENGINE|RUBY_VERSION|RUBY_PLATFORM|RUBY_DESCRIPTION|RUBY_PATCHLEVEL/
  SKIP_SIDE = %w[.args .stdin .threads .wrap .wasm_abort].freeze

  module_function

  def run(cmd, t, chdir: nil, env: {})
    opts = { pgroup: true }
    opts[:chdir] = chdir if chdir
    Open3.popen3(env, *cmd, **opts) do |i, so, se, th|
      i.close
      a = Thread.new { so.read }
      b = Thread.new { se.read }
      unless th.join(t)
        Process.kill('KILL', -th.pid) rescue nil
        th.join
        return [a.value, b.value, :timeout]
      end
      [a.value, b.value, th.value]
    end
  end

  # CRuby line coverage of `path` (the program's own stdout is discarded).
  COV_WRAPPER = <<~'RUBY'
    require 'coverage'
    require 'json'
    out, prog = ARGV.shift(2)
    Coverage.start(lines: true)
    at_exit { File.write(out, JSON.dump(Coverage.result.fetch(File.expand_path(prog), {})[:lines])) }
    load prog
  RUBY

  def coverage(path, dir)
    w = File.join(dir, 'cov_wrapper.rb')
    File.write(w, COV_WRAPPER) unless File.exist?(w)
    out = File.join(dir, 'cov.json')
    File.delete(out) if File.exist?(out)
    run([*RUBY, w, out, path], 30)
    return nil unless File.exist?(out)
    lines = JSON.parse(File.read(out))
    return nil unless lines
    lines.each_with_index.to_h { |c, i| [i + 1, c] }
  end

  # Spinel's GC stress (its docs/internals/gc.md): a collection at every allocation, what it frees poisoned and kept out
  # of reuse, and the collector's own checks on.
  GC_STRESS = { 'SPINEL_GC_STRESS' => '2', 'SPINEL_GC_VERIFY' => '1' }.freeze

  # Run once more, under GC stress, a build whose plain run printed `out` and ended with `status`: it must print the
  # same and end the same way. A plain run mostly answers right even when a collection frees an object that is still
  # in use (a value missing from the GC roots); this run does not. Returns [tier or nil, stdout, stderr]. A timeout is
  # not a difference, since every allocation now costs a collection.
  def gc_stress(bin, out, status)
    so, se, ss = run([bin], 60, env: GC_STRESS)
    tier =
      if ss == :timeout then :stress_timeout
      elsif ss.signaled? && !status.signaled? then :stress_crash
      elsif so != out || ss.to_i != status.to_i then :stress_wrong
      end
    [tier, so, se]
  end

  # Tiers a widening warning can move aside (`--warn-widen yes`).
  WIDEN_TIERS = %i[wrong build crash timeout compile_timeout stress_crash stress_wrong].freeze

  # The warnings of Spinel's `--warn-widen` for `path` (a parameter or return that widened to untyped, the boxed slow
  # path), without the file:line:col that a mutation shifts: one entry per warning, so a multiset can be compared.
  # The flag stops Spinel pruning methods nothing calls, so it changes the C: it is a second compile, never the build
  # that is checked.
  def widen_warnings(spinel, path, dir, name)
    _, ce, = run([spinel, '--warn-widen', path, '-o', File.join(dir, "#{name}-ww")], 120)
    ce.to_s.lines.grep(/\bwarning: .*widened to untyped/).map { |l| l.sub(/\Aspinel: \S+?:\d+:\d+: /, '').strip }
  end

  # The widening warnings the mutant has and the seed has not ([] when none).
  def new_widenings(seed_ww, mutant_ww)
    left = seed_ww.tally
    mutant_ww.reject { |w| left[w].to_i.positive? && (left[w] -= 1) }
  end

  def parse_opts(argv, extra = {})
    opt = { tests: nil, limit: 100, mutants: 3, jobs: 4, seed: 1, edits: 2, out: nil, spinel: nil,
            gc_stress: nil, warn_widen: nil }.merge(extra)
    a = argv.dup
    until a.empty?
      k = a.shift
      raise "unknown option #{k}" unless k.start_with?('--')
      key = k.delete_prefix('--').tr('-', '_').to_sym
      v = a.shift
      opt[key] = opt[key].is_a?(Integer) ? Integer(v) : v
    end
    opt[:spinel] ||= default_spinel or abort 'spinel not found: pass --spinel PATH or set SPINEL'
    opt[:tests] ||= default_tests(opt[:spinel])
    abort "no seeds match #{opt[:tests]}: pass --tests GLOB or set SPINEL_TESTS" if test_files(opt[:tests]).empty?
    opt
  end

  # A glob, or `@FILE` naming a file with one seed path per line (relative paths are relative to FILE).
  def test_files(spec)
    return Dir.glob(spec) unless spec.start_with?('@')
    list = spec.delete_prefix('@')
    File.readlines(list, chomp: true).reject(&:empty?).map { |l| File.expand_path(l, File.dirname(list)) }.uniq
  end

  # The compiler: $SPINEL, else `spinel` on PATH.
  def default_spinel
    return ENV['SPINEL'] unless ENV['SPINEL'].to_s.empty?
    ENV['PATH'].to_s.split(File::PATH_SEPARATOR).map { |d| File.join(d, 'spinel') }.find { |f| File.executable?(f) }
  end

  # The seeds: $SPINEL_TESTS, else test/*.rb of the checkout the compiler lives in (`spinel` and `bin/spinel` both
  # resolve to <checkout>/bin/spinel).
  def default_tests(spinel)
    return ENV['SPINEL_TESTS'] unless ENV['SPINEL_TESTS'].to_s.empty?
    File.join(File.dirname(File.dirname(File.realpath(spinel))), 'test', '*.rb')
  end

  def seeds(opt)
    files = test_files(opt[:tests]).sort.select do |f|
      next false unless File.exist?("#{f}.expected")
      next false if SKIP_SIDE.any? { |x| File.exist?("#{f}#{x}") }
      s = File.read(f, encoding: 'UTF-8')
      s.valid_encoding? && s !~ SKIP_SRC
    end
    files.shuffle(random: Random.new(opt[:seed])).first(opt[:limit])
  end

  # prefilter: optional ->(src, ctx) { bool }, run before the seed is built (cheap checks such as "has dead code")
  def drive(opt, tool, prefilter: nil, &mutator)
    files = seeds(opt)
    work = File.join(ENV['TMPDIR'] || '/tmp', "emi-#{tool}-#{Process.pid}")
    FileUtils.mkdir_p(work)
    q = Queue.new
    files.each { |f| q << f }
    stats = Hash.new(0)
    lock = Mutex.new
    Array.new(opt[:jobs]) do
      Thread.new do
        while (f = (q.pop(true) rescue nil))
          begin
            one_seed(f, opt, work, stats, lock, prefilter, &mutator)
          rescue StandardError => e
            lock.synchronize { stats[:tool_error] += 1; warn "#{f}: #{e.class}: #{e.message}" }
          end
        end
      end
    end.each(&:join)
    $stderr.puts
    FileUtils.mkdir_p(opt[:out])
    summary = stats.sort_by { |k, _| k.to_s }.map { |k, v| "#{k}=#{v}" }.join(' ')
    puts summary
    File.open(File.join(opt[:out], 'summary.tsv'), 'a') do |fh|
      fh.puts "#{Time.now}\t#{tool}\tseed=#{opt[:seed]}\tlimit=#{opt[:limit]}\t#{opt.slice(:mode, :guard, :payload, :gc_stress, :warn_widen).compact.map { |k, v| "#{k}=#{v}" }.join(' ')}\t#{summary}"
    end
    FileUtils.rm_rf(work)
  end

  def one_seed(f, opt, work, stats, lock, prefilter)
    base = File.basename(f, '.rb')
    mine = Hash.new(0)
    bump = ->(k) { lock.synchronize { stats[k] += 1; mine[k] += 1 } }
    dir = File.join(work, base)
    FileUtils.mkdir_p(dir)
    src = File.read(f, encoding: 'UTF-8')
    o0 = File.join(dir, 'orig.rb')
    File.write(o0, src)
    ctx = Hash.new { |h, k| h[k] = (k == :coverage ? coverage(o0, dir) : nil) }
    ctx[:dir] = dir
    ctx[:opt] = opt
    if prefilter && !prefilter.call(src, ctx)
      bump[:seed_filtered]
      return
    end
    # The local CRuby must agree with `.expected` (written by a newer CRuby): otherwise coverage and the meaning check
    # describe another program than the one Spinel's output is compared against.
    expected = File.read("#{f}.expected")
    r0, _, rs0 = run([*RUBY, o0], 20)
    if rs0 == :timeout || r0 != expected
      bump[:seed_ruby_mismatch]
      return
    end
    _, _, cs = run([opt[:spinel], o0, '-o', File.join(dir, 'orig')], 120)
    unless cs != :timeout && cs.success?
      bump[:seed_nobuild]
      return
    end
    out0, _, rs = run([File.join(dir, 'orig')], 20)
    if rs == :timeout || out0 != expected
      bump[:seed_mismatch]
      return
    end
    # GC stress is a check of the mutants only when the seed itself passes it; otherwise they get the plain check only
    stress = false
    if opt[:gc_stress] == 'yes'
      st, = gc_stress(File.join(dir, 'orig'), out0, rs)
      st ? bump[:"seed_#{st}"] : stress = true
    end
    rng = Random.new(opt[:seed] * 100_003 + base.sum)
    opt[:mutants].times do |mi|
      m, edits = yield(src, rng, ctx)
      unless m
        bump[:no_mutant]
        next
      end
      next if m == src
      mp = File.join(dir, "m#{mi}.rb")
      File.write(mp, m)
      rm, = run([*RUBY, mp], 20)
      if rm != r0
        bump[:mut_bad]
        next
      end
      mb = File.join(dir, "m#{mi}")
      _, ce, cs = run([opt[:spinel], mp, '-o', mb], 120)
      so = se = nil
      tier =
        if cs == :timeout then :compile_timeout
        elsif !cs.success? || !File.exist?(mb)
          ce =~ /^spinel: \S+\.rb:\d+:/ && ce !~ / error: / ? :refused : :build
        else
          so, se, ss = run([mb], 20)
          if ss == :timeout then :timeout
          elsif ss.signaled? then :crash
          elsif so != out0 then :wrong
          else :ok
          end
        end
      if tier == :ok && stress
        st, sso, sse = gc_stress(mb, so, ss)
        tier, so, se = st, sso, sse if st
      end
      # A difference whose mutant widens a parameter or return the seed did not (Spinel's --warn-widen) is a bug of
      # the boxed path: kept apart as widen_<tier> and counted, so a report can leave it out.
      ww = nil
      if opt[:warn_widen] == 'yes' && WIDEN_TIERS.include?(tier)
        ctx[:seed_ww] ||= widen_warnings(opt[:spinel], o0, dir, 'orig')
        ww = new_widenings(ctx[:seed_ww], widen_warnings(opt[:spinel], mp, dir, "m#{mi}"))
        tier = :"widen_#{tier}" unless ww.empty?
      end
      bump[tier]
      next if %i[ok refused stress_timeout].include?(tier)

      d = File.join(opt[:out], tier.to_s, "#{base}-#{mi}")
      FileUtils.mkdir_p(d)
      FileUtils.cp(f, File.join(d, 'orig.rb'))
      File.write(File.join(d, 'mutant.rb'), m)
      File.write(File.join(d, 'edits.txt'), edits.join("\n") + "\n")
      File.write(File.join(d, 'err.txt'), ce.to_s + (se ? "\n--- stderr\n#{se}" : ''))
      File.write(File.join(d, 'expected.txt'), out0)
      File.write(File.join(d, 'got.txt'), so.to_s) if so
      File.write(File.join(d, 'widen.txt'), ww.join("\n") + "\n") if ww && !ww.empty?
      lock.synchronize { $stderr.print "[#{base}:#{tier}]" }
    end
  ensure
    FileUtils.rm_rf(dir) if dir
    # one line per seed: what happened to it and to its mutants, for reports per seed (fix_report.rb)
    if mine
      lock.synchronize do
        FileUtils.mkdir_p(opt[:out])
        line = "#{f}\t#{mine.sort_by { |k, _| k.to_s }.map { |k, v| "#{k}=#{v}" }.join(' ')}"
        File.open(File.join(opt[:out], 'seeds.tsv'), 'a') { |fh| fh.puts line }
      end
    end
  end

  # Build `src` with Spinel and run it; [stdout, stderr] or nil when it does not build / run.
  def spinel_run(src, dir, name, opt)
    path = File.join(dir, "#{name}.rb")
    File.write(path, src)
    bin = File.join(dir, name)
    _, _, cs = run([opt[:spinel], path, '-o', bin], 120)
    return nil unless cs != :timeout && cs.success? && File.exist?(bin)
    so, se, ss = run([bin], 20)
    return nil if ss == :timeout
    [so, se]
  end

  def helper_offset(src) = src.b[/\A(?:[ \t]*(?:#[^\n]*)?\n)*/n].bytesize

  # Apply [offset, length, replacement] edits (byte offsets into src).
  def splice(src, edits)
    out = src.b.dup
    edits.sort_by { |o, _, _| -o }.each { |o, len, t| out[o, len] = t.b }
    out.force_encoding('UTF-8')
  end
end
