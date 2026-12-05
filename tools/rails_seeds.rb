# Build EMI seeds from Rails' ActiveSupport tests: one program per test method, with the ActiveSupport source the test
# reaches inlined, so that the mutators edit Rails' code as well as the test.
#
# For each test method:
#   1. Take the test class's helpers (defs, constants, nested classes, `setup` / `teardown` in any of their forms), the
#      one test (`def test_x` or `test "x" do`), and the test file's own definitions that the test reaches by name.
#   2. Inline ActiveSupport files, each after the files it requires:
#      - the file the test file is named after, whole (core_ext/array/wrap_test.rb -> core_ext/array/wrap.rb);
#      - the files ActiveSupport's constants the test names live in (`ActiveSupport::Inflector`);
#      - of the files the test file requires, and of a core_ext aggregate (core_ext/array.rb), for each method the
#        test calls that core objects do not already have, the one file that defines it with the least code behind it.
#      Every `require` and `autoload :X` becomes `nil`. Libraries outside ActiveSupport are left out, except small
#      stubs for concurrent/map, delegate, i18n and cgi/escape (and ActiveSupport's i18n.rb and weak_set.rb, which
#      load locale files and wrap ObjectSpace::WeakMap). Words the mutators' harness leaves out are rewritten where
#      that keeps what the code does (Lib#parse).
#   3. Run CRuby. While it stops on a constant or a method ActiveSupport defines (`uninitialized constant
#      ActiveSupport::Foo`, `undefined method 'pluralize'`), add the file that defines it, ahead of the inlined file
#      that missed it, and run again.
#   4. Keep the program when CRuby prints at least one `ok`, no `NG` and the same twice, and Spinel builds it and prints
#      the same: OUT/seeds/<name>.rb with `.expected`. A program CRuby passes and Spinel does not is written to
#      OUT/failing/<name>.rb with `.expected` and `.spinel` (Spinel's output or error): candidates with no mutation.
#      One Spinel refuses goes to OUT/failing/<name>.rb.refused (the refusal).
#
# OUT/stats.tsv has one line per test method: name, status, the ActiveSupport files inlined, lines of library code.
# RAILS_SEEDS_DEBUG=1 prints what each CRuby run missed and the file added for it.
#
# ruby tools/rails_seeds.rb [--rails ~/rails] [--tests 'activesupport/test/**/*_test.rb'] [--spinel PATH] [--jobs 4]
#                           [--out out/rails-seeds] [--only REGEX] [--limit N] [--max-lines 3000] [--keep DIR]
require 'prism'
require 'fileutils'
require 'tmpdir'
require_relative '../lib/harness'

opt = { rails: File.expand_path('~/rails'), tests: 'activesupport/test/**/*_test.rb', spinel: EMI.default_spinel,
        jobs: 4, out: File.join(EMI::ROOT, 'out', 'rails-seeds'), only: nil, limit: nil, max_lines: 3000, keep: nil }
a = ARGV.dup
until a.empty?
  k = a.shift.delete_prefix('--').tr('-', '_').to_sym
  abort "unknown option --#{k}" unless opt.key?(k)
  opt[k] = %i[jobs limit max_lines].include?(k) ? Integer(a.shift) : a.shift
end
abort 'no Spinel: pass --spinel or set $SPINEL' unless opt[:spinel]
opt[:rails] = File.expand_path(opt[:rails])
LIB = File.join(opt[:rails], 'activesupport', 'lib')
TEST_ROOT = File.join(opt[:rails], 'activesupport', 'test')

SHIM = <<~'RUBY'
  def __rt_ok(n) = puts("ok #{n}")
  def __rt_ng(n, info = nil) = puts("NG #{n} #{info}")
  def __rt_check(n, v, info = nil) = v ? __rt_ok(n) : __rt_ng(n, info)
  def assert(v, msg = nil) = __rt_check("assert", v, v.inspect)
  def assert_not(v, msg = nil) = __rt_check("not", !v, v.inspect)
  def refute(v, msg = nil) = __rt_check("not", !v, v.inspect)
  def pass(msg = nil) = __rt_ok("pass")
  def assert_block(msg = nil) = __rt_check("block", yield)
  def assert_equal(exp, act, msg = nil) = __rt_check("equal", exp == act, "#{exp.inspect} #{act.inspect}")
  def assert_not_equal(exp, act, msg = nil) = __rt_check("not_equal", exp != act, act.inspect)
  def refute_equal(exp, act, msg = nil) = __rt_check("not_equal", exp != act, act.inspect)
  def assert_nil(v, msg = nil) = __rt_check("nil", v.nil?, v.inspect)
  def assert_not_nil(v, msg = nil) = __rt_check("not_nil", !v.nil?)
  def refute_nil(v, msg = nil) = __rt_check("not_nil", !v.nil?)
  def assert_same(exp, act, msg = nil) = __rt_check("same", exp.equal?(act), "#{exp.inspect} #{act.inspect}")
  def assert_not_same(exp, act, msg = nil) = __rt_check("not_same", !exp.equal?(act))
  def refute_same(exp, act, msg = nil) = __rt_check("not_same", !exp.equal?(act))
  def assert_kind_of(c, v, msg = nil) = __rt_check("kind_of", v.is_a?(c), v.class.inspect)
  def assert_not_kind_of(c, v, msg = nil) = __rt_check("not_kind_of", !v.is_a?(c))
  def refute_kind_of(c, v, msg = nil) = __rt_check("not_kind_of", !v.is_a?(c))
  def assert_instance_of(c, v, msg = nil) = __rt_check("instance_of", v.instance_of?(c), v.class.inspect)
  def assert_not_instance_of(c, v, msg = nil) = __rt_check("not_instance_of", !v.instance_of?(c))
  def refute_instance_of(c, v, msg = nil) = __rt_check("not_instance_of", !v.instance_of?(c))
  def assert_respond_to(v, m, msg = nil) = __rt_check("respond_to", v.respond_to?(m))
  def assert_not_respond_to(v, m, msg = nil) = __rt_check("not_respond_to", !v.respond_to?(m))
  def refute_respond_to(v, m, msg = nil) = __rt_check("not_respond_to", !v.respond_to?(m))
  def assert_includes(c, x, msg = nil) = __rt_check("include", c.include?(x))
  def assert_not_includes(c, x, msg = nil) = __rt_check("not_include", !c.include?(x))
  def refute_includes(c, x, msg = nil) = __rt_check("not_include", !c.include?(x))
  def assert_empty(c, msg = nil) = __rt_check("empty", c.empty?, c.inspect)
  def assert_not_empty(c, msg = nil) = __rt_check("not_empty", !c.empty?)
  def refute_empty(c, msg = nil) = __rt_check("not_empty", !c.empty?)
  def __rt_match(re, s) = re.is_a?(String) ? s.include?(re) : re.match?(s)
  def assert_match(re, s, msg = nil) = __rt_check("match", __rt_match(re, s), s.inspect)
  def assert_no_match(re, s, msg = nil) = __rt_check("no_match", !__rt_match(re, s), s.inspect)
  def assert_not_match(re, s, msg = nil) = __rt_check("no_match", !__rt_match(re, s), s.inspect)
  def refute_match(re, s, msg = nil) = __rt_check("no_match", !__rt_match(re, s), s.inspect)
  def assert_in_delta(exp, act, d = 0.001, msg = nil) = __rt_check("in_delta", (exp - act).abs <= d, act.inspect)
  def assert_predicate(v, m, msg = nil) = __rt_check("predicate", v.send(m))
  def assert_not_predicate(v, m, msg = nil) = __rt_check("not_predicate", !v.send(m))
  def refute_predicate(v, m, msg = nil) = __rt_check("not_predicate", !v.send(m))
  def assert_operator(a, op, b, msg = nil) = __rt_check("operator", a.send(op, b))
  def assert_not_operator(a, op, b, msg = nil) = __rt_check("not_operator", !a.send(op, b))
  def refute_operator(a, op, b, msg = nil) = __rt_check("not_operator", !a.send(op, b))
  def flunk(msg = nil) = __rt_ng("flunk", msg)
  def assert_nothing_raised(*args)
    r = yield
    __rt_ok("nothing_raised")
    r
  end
  def assert_raise(*args)
    ks = args.reject { |x| x.is_a?(String) }
    ks = [StandardError] if ks.empty?
    begin
      yield
    rescue Exception => e
      if ks.any? { |k| e.is_a?(k) }
        __rt_ok("raise")
      else
        __rt_ng("raise", e.class.inspect)
      end
      return e
    end
    __rt_ng("raise", "none")
    nil
  end
  def assert_raises(*args, &b) = assert_raise(*args, &b)
  def assert_throws(tag, msg = nil)
    done = false
    catch(tag) do
      yield
      done = true
    end
    __rt_check("throw", !done)
  end
RUBY

STUBS = {
  'concurrent/map' => <<~'RUBY',
    module Concurrent
      class Map
        def initialize(*) = (@h = {})
        def [](k) = @h[k]
        def []=(k, v)
          @h[k] = v
        end
        def key?(k) = @h.key?(k)
        def fetch(k, *d)
          return @h[k] if @h.key?(k)
          return yield(k) if block_given?
          raise KeyError, "key not found" if d.empty?
          d[0]
        end
        def compute_if_absent(k) = @h.key?(k) ? @h[k] : (@h[k] = yield)
        def put_if_absent(k, v) = @h.key?(k) ? @h[k] : (@h[k] = v; nil)
        def delete(k) = @h.delete(k)
        def each_pair(&b) = @h.each_pair(&b)
        def keys = @h.keys
        def values = @h.values
        def size = @h.size
        def clear = @h.clear
      end
    end
  RUBY
  # stdlib's delegate.rb dups Kernel and undefines its methods; this one forwards what Object does not answer
  'delegate' => <<~'RUBY',
    class Delegator
      def initialize(obj)
        __setobj__(obj)
      end
      def method_missing(m, *args, &block)
        target = __getobj__
        target.respond_to?(m) ? target.__send__(m, *args, &block) : super
      end
      def respond_to_missing?(m, include_private = false) = __getobj__.respond_to?(m, include_private)
      def ==(obj) = obj.equal?(self) || __getobj__ == obj
      def !=(obj) = !(self == obj)
      def eql?(obj) = obj.equal?(self) || obj.eql?(__getobj__)
      def self.public_api = %i[__getobj__ __setobj__ method_missing respond_to_missing? == != eql? methods public_methods]
    end
    class SimpleDelegator < Delegator
      def __getobj__ = @delegate_sd_obj
      def __setobj__(obj)
        @delegate_sd_obj = obj
      end
    end
  RUBY
  'i18n' => <<~'RUBY',
    module I18n
      class << self
        def locale = (@locale ||= :en)
        def locale=(l)
          @locale = l
        end
        def default_locale = :en
        def available_locales = [:en]
        def enforce_available_locales = false
        def load_path = (@load_path ||= [])
        def fallbacks = Hash.new { |h, k| h[k] = [k] }
        def translate(key, **opts)
          d = opts[:default]
          d = d.first if d.is_a?(Array)
          opts.key?(:default) && !d.is_a?(Symbol) ? d : "translation missing: #{key}"
        end
        def t(key, **opts) = translate(key, **opts)
        def transliterate(s, replacement: "?", **) = s.gsub(/[^\x00-\x7f]/, replacement)
        def with_locale(l)
          old = locale
          self.locale = l
          yield
        ensure
          self.locale = old
        end
      end
    end
  RUBY
  'cgi/escape' => <<~'RUBY',
    class CGI
      def self.escape(s)
        s.to_s.bytes.map { |b| c = b.chr; c.match?(/[a-zA-Z0-9_.~-]/) ? c : (b == 32 ? "+" : format("%%%02X", b)) }.join
      end
      def self.escapeURIComponent(s) = escape(s).gsub("+", "%20")
      def self.unescape(s) = s.to_s.tr("+", " ").gsub(/%([0-9a-fA-F]{2})/) { $1.hex.chr }
      def self.escapeHTML(s)
        s.to_s.gsub(/[&<>"']/, "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", '"' => "&quot;", "'" => "&#39;")
      end
    end
  RUBY
}.freeze
STUB_ALIAS = { 'cgi/util' => 'cgi/escape', 'cgi' => 'cgi/escape' }.freeze

# ActiveSupport files replaced in full: [the libraries they stand for, their text]. i18n.rb loads the gem's locale
# files; weak_set.rb is an ObjectSpace::WeakMap, which the mutators' harness leaves out.
LIB_STUBS = {
  'active_support/i18n' => [['ext:i18n'], ''],
  'active_support/weak_set' => [[], <<~'RUBY'],
    module ActiveSupport
      class WeakSet
        def initialize = (@h = {})
        def [](o) = @h.key?(o)
        def include?(o) = @h.key?(o)
        def []=(o, _v)
          @h[o] = true
        end
        def <<(o)
          @h[o] = true
        end
        def to_a = @h.keys
        def each(&b) = @h.each_key(&b)
      end
    end
  RUBY
}.freeze

# Method names every core object already has: a core_ext aggregate is not cut down to a file for one of these alone
# (a test calling `to_s` does not need core_ext/date/conversions).
BUILTIN_NAMES = [BasicObject, Object, Kernel, Comparable, Enumerable, String, Symbol, Array, Hash, Integer, Float,
                 Numeric, Range, Module, Class, NilClass, Proc, Regexp, Exception]
                .flat_map { |k| k.instance_methods + k.private_instance_methods }.to_set.freeze

# Test code (the test, its helpers and setup) that uses any of these is left out: it needs processes, threads, files,
# IO, time, randomness, warnings or deprecations, mocks, or the test framework itself.
SKIP = /\bThread\b|\bFiber\b|Ractor|ractor|\bMutex\b|\bQueue\b|\bFile\b|\bIO\b|\bDir\b|Process|\bfork\b|spawn|system|`|%x|
  \beval\b|_eval\s*\(?\s*["'%<]|\bEncoding\b|encode|force_encoding|\$std|\$VERBOSE|\$DEBUG|STDOUT|STDERR|Tempfile|
  Marshal|Timeout|at_exit|\brand\b|Random|srand|SecureRandom|object_id|\bskip\b|\bpend\b|\bsleep\b|Warning|\bwarn\b|
  \bENV\b|Time\.now|Time\.current|Date\.today|\btravel|freeze_time|time_zone|with_env_tz|with_tz|in_time_zone|
  deprecat|assert_called|assert_not_called|\bstub\b|\bstubs\b|expects|Mock|mock|assert_changes|assert_no_changes|
  assert_difference|assert_no_difference|assert_output|assert_silent|capture_io|capture\(|silence|Testing::|
  Benchmark|\bexit\b|\babort\b|DATA|__END__|\brefine\b|\busing\b|Logger|StringIO|YAML|Psych|Notifications|
  ObjectSpace|\bGC\b|Minitest|TestCase|assert_pattern|assert_in_epsilon|assert_mock|assert_send|
  assert_not_deprecated|assert_deprecated|run_in_isolation|in_isolation|fixture|tmpdir|Pathname/x

# Calls of the test framework's class-level DSL, dropped from a test class's body.
DSL_DROP = %i[parallelize i_suck_and_my_tests_are_order_dependent! make_my_diffs_pretty! test_order].freeze

TEST_SUPER = /\A(?:::)?(?:ActiveSupport::TestCase|Minitest::Test|ActiveSupport::Testing::\w+|TestCase)\z/

OPS = %w[< <= > >= == != === =~ + - * / % ** & | ^ << >> <=> eql? equal?].freeze

def stmts(node) = node&.body.is_a?(Prism::StatementsNode) ? node.body.body : []

def each_node(root)
  stack = [root]
  until stack.empty?
    n = stack.pop
    next unless n
    yield n
    n.compact_child_nodes.each { |c| stack << c }
  end
end

def require_call?(n)
  n.is_a?(Prism::CallNode) && n.receiver.nil? && %i[require require_relative].include?(n.name) &&
    n.arguments&.arguments&.size == 1 && n.arguments.arguments[0].is_a?(Prism::StringNode)
end

def underscore(s) = s.gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase

# Method names and constant names a piece of code mentions (calls with any receiver, Symbol literals, constants).
def names_in(src)
  r = Prism.parse(src)
  calls = []
  consts = []
  each_node(r.value) do |n|
    case n
    when Prism::CallNode then calls << n.name
    when Prism::SymbolNode then calls << n.unescaped.to_sym if n.unescaped =~ /\A[a-z_]\w*[?!=]?\z/
    when Prism::ConstantReadNode, Prism::ConstantPathNode then consts << n.name
    end
  end
  [calls.uniq, consts.uniq]
end

# Rewrite assert_predicate / assert_operator with literal Symbols into direct calls, so the seed calls the method
# itself rather than through `send` in the shim.
def rewrite_asserts(src)
  res = Prism.parse(src)
  return src unless res.success?
  edits = []
  each_node(res.value) do |n|
    next unless n.is_a?(Prism::CallNode) && n.receiver.nil? && n.arguments && n.block.nil?
    args = n.arguments.arguments
    s = ->(x) { x.location.slice }
    rep =
      case n.name
      when :assert_predicate, :assert_not_predicate, :refute_predicate
        next unless (2..3).cover?(args.size) && args[1].is_a?(Prism::SymbolNode)
        m = args[1].unescaped
        next unless m =~ /\A[a-z_][a-zA-Z0-9_]*[?!]?\z/
        "#{n.name == :assert_predicate ? 'assert' : 'assert_not'}((#{s[args[0]]}).#{m})"
      when :assert_operator, :assert_not_operator, :refute_operator
        next unless (3..4).cover?(args.size) && args[1].is_a?(Prism::SymbolNode)
        op = args[1].unescaped
        expr = if OPS.include?(op) && op !~ /\?\z/ then "(#{s[args[0]]}) #{op} (#{s[args[2]]})"
               elsif op =~ /\A[a-z_][a-zA-Z0-9_]*[?!]?\z/ then "(#{s[args[0]]}).#{op}(#{s[args[2]]})"
               else next
               end
        "#{n.name == :assert_operator ? 'assert' : 'assert_not'}(#{expr})"
      else next
      end
    edits << [n.location.start_offset, n.location.length, rep]
  end
  # nested rewrites would overlap: keep the outermost
  edits = edits.reject { |o, l, _| edits.any? { |o2, l2, _| o2 < o && o + l <= o2 + l2 } }
  EMI.splice(src, edits)
end

# ActiveSupport's lib directory: each file's requires, the methods it defines, and its text with the requires and
# comments taken out.
class Lib
  Info = Struct.new(:feature, :requires, :defs, :body, :lines, :consts)

  def initialize(dir)
    @dir = dir
    @info = {}
    @lock = Mutex.new
  end

  def path(f) = File.join(@dir, "#{f}.rb")
  def exist?(f) = f.start_with?('active_support') && f != 'active_support' && File.file?(path(f))

  def [](f)
    return nil unless exist?(f)
    @lock.synchronize { @info[f] ||= parse(f) }
  end

  # core_ext.rb and core_ext/<x>.rb only require other files: they are cut down to what the test calls.
  def aggregate?(f) = f.match?(%r{\Aactive_support/core_ext(?:/[a-z_]+)?\z})

  def resolve(arg, kind, from)
    if kind == :require_relative
      rel = File.expand_path(arg, File.dirname(path(from))).delete_suffix('.rb').delete_prefix("#{@dir}/")
      return rel if exist?(rel)
    elsif exist?(arg)
      return arg
    end
    "ext:#{arg}"
  end

  # A file's text with every `require` / `require_relative` and every receiverless `autoload :X` made `nil` (the
  # constant is added when CRuby misses it), comments and `__END__` data taken out, and RUBY_VERSION, RUBY_ENGINE,
  # `__FILE__` and `__LINE__` written as the literals they are on this CRuby (the harness leaves those words out).
  # Where a word the harness leaves out only places generated code or compares two blocks' places, the place is
  # replaced: `caller_locations` (the file and line `delegate` and `mattr_accessor` give `module_eval`) answers one
  # fixed location of the file, `caller` answers [], and `b.source_location` (Concern's check that `included` got one
  # block) becomes `(b)`. Also the methods it defines,
  # and the constants it defines (full names; a `module` may be a reopening, a `class` or a constant write is not).
  def parse(f)
    if LIB_STUBS[f]
      reqs, text = LIB_STUBS[f]
      root = Prism.parse(text).value
      return Info.new(f, reqs, defs_in(root), text, text.lines.size, consts_in(root))
    end
    src = File.read(path(f), encoding: 'UTF-8')
    res = Prism.parse(src)
    reqs = []
    edits = []
    taken = [] # ranges already edited as a whole
    each_node(res.value) do |n|
      taken << (n.location.start_offset...n.location.end_offset) if require_call?(n)
    end
    each_node(res.value) do |n|
      next if taken.any? { |r| r.cover?(n.location.start_offset) } && !require_call?(n)
      if (rep = split_skip_words(n))
        taken << (n.location.start_offset...n.location.end_offset)
        edits << [n.location.start_offset, n.location.length, rep]
      elsif require_call?(n)
        reqs << [n.location.start_offset, resolve(n.arguments.arguments[0].unescaped, n.name, f)]
        edits << [n.location.start_offset, n.location.length, 'nil']
      elsif n.is_a?(Prism::CallNode) && n.receiver.nil? && n.name == :autoload && n.arguments && n.block.nil?
        edits << [n.location.start_offset, n.location.length, 'nil']
      elsif n.is_a?(Prism::ConstantReadNode) && LITERALS[n.name]
        edits << [n.location.start_offset, n.location.length, LITERALS[n.name]]
      elsif n.is_a?(Prism::SourceFileNode)
        edits << [n.location.start_offset, n.location.length, "\"#{f}.rb\""]
      elsif n.is_a?(Prism::SourceLineNode)
        edits << [n.location.start_offset, n.location.length, n.location.start_line.to_s]
      elsif n.is_a?(Prism::CallNode) && n.receiver.nil? && n.name == :caller_locations
        edits << [n.location.start_offset, n.location.length, %([Struct.new(:path, :lineno).new("#{f}.rb", 1)])]
      elsif n.is_a?(Prism::CallNode) && n.receiver.nil? && n.name == :caller
        edits << [n.location.start_offset, n.location.length, '[]']
      elsif n.is_a?(Prism::CallNode) && n.receiver && n.name == :source_location && n.arguments.nil?
        taken << (n.location.start_offset...n.location.end_offset)
        edits << [n.location.start_offset, n.location.length, "(#{n.receiver.location.slice})"]
      end
    end
    res.comments.each { |c| edits << [c.location.start_offset, c.location.length, ''] }
    edits << [res.data_loc.start_offset, res.data_loc.length, ''] if res.data_loc
    body = EMI.splice(src, edits)
    Info.new(f, reqs.sort.map(&:last).uniq, defs_in(res.value), body, body.lines.count { |l| l.strip != '' },
             consts_in(res.value))
  end

  # A plain string literal, or a %w / %i list, holding a word the harness leaves out (`%w(__LINE__ ...)` in
  # delegation.rb): the same value with the word split into adjacent literals ("__LI" "NE__"). nil for any other node.
  def split_skip_words(n)
    skip = ->(str) { str.valid_encoding? && str.match?(EMI::SKIP_SRC) }
    lit = lambda do |str|
      return str.inspect unless skip.(str)
      parts = []
      rest = str
      while (m = rest.match(EMI::SKIP_SRC))
        cut = m.begin(0) + [m[0].size / 2, 1].max
        parts << rest[0, cut]
        rest = rest[cut..]
      end
      parts << rest
      parts.map(&:inspect).join(' ')
    end
    case n
    when Prism::StringNode
      return nil unless n.opening_loc && %w[" '].include?(n.opening_loc.slice) && skip.(n.unescaped)
      lit.(n.unescaped)
    when Prism::ArrayNode
      open = n.opening_loc&.slice.to_s
      return nil unless open.match?(/\A%[wWiI]/)
      return nil unless n.elements.all? { |e| e.is_a?(Prism::StringNode) || e.is_a?(Prism::SymbolNode) }
      return nil unless n.elements.any? { |e| skip.(e.unescaped) }
      sym = open.match?(/\A%[iI]/)
      "[#{n.elements.map { |e| sym ? "(#{lit.(e.unescaped)}).to_sym" : lit.(e.unescaped) }.join(', ')}]"
    end
  end

  def defs_in(root)
    defs = []
    each_node(root) { |n| defs << n.name if n.is_a?(Prism::DefNode) }
    defs.uniq
  end

  # [[full name, :module | :class | :const], ...] with the nesting the file writes
  def consts_in(root)
    out = []
    walk = lambda do |node, scope|
      node.compact_child_nodes.each do |n|
        case n
        when Prism::ModuleNode, Prism::ClassNode
          path = n.constant_path.location.slice.delete_prefix('::').split('::')
          full = n.constant_path.location.slice.start_with?('::') ? path : scope + path
          out << [full.join('::'), n.is_a?(Prism::ModuleNode) ? :module : :class]
          walk.(n, full)
        when Prism::ConstantWriteNode
          out << [(scope + [n.name.to_s]).join('::'), :const]
          walk.(n, scope)
        when Prism::DefNode, Prism::SingletonClassNode
          next
        else
          walk.(n, scope)
        end
      end
    end
    walk.(root, [])
    out.uniq
  end

  def features
    @features ||= Dir.glob(File.join(@dir, 'active_support', '**', '*.rb'))
                     .map { |p| p.delete_prefix("#{@dir}/").delete_suffix('.rb') }.reject { |f| aggregate?(f) }.sort
  end

  # name => [features defining a method of that name], over every file of lib
  def method_index
    @method_index ||= begin
      idx = Hash.new { |h, k| h[k] = [] }
      features.each { |f| self[f].defs.each { |m| idx[m] << f } }
      idx
    end
  end

  # full constant name => [[feature, kind], ...]
  def const_index
    @const_index ||= begin
      idx = Hash.new { |h, k| h[k] = [] }
      features.each { |f| self[f].consts.each { |c, kind| idx[c] << [f, kind] } }
      idx
    end
  end

  # The file that defines the constant `name`, looked up as Ruby would from where it was missed: `A::B::C` is tried as
  # `A::B::C`, `A::C`, `C`, and as `ActiveSupport::C` (a test reaches ActiveSupport's constants from its own scope). A
  # file named after the constant wins, then one that defines it with `class` or a constant write, then the shortest.
  def const_feature(name, exclude = [])
    parts = name.delete_prefix('::').split('::')
    leaf = parts.last
    tries = (0...parts.size).to_a.reverse.map { |i| (parts[0, i] + [leaf]).join('::') }
    tries << "ActiveSupport::#{leaf}" unless tries.include?("ActiveSupport::#{leaf}")
    tries.each do |t|
      cands = const_index[t].reject { |f, _| exclude.include?(f) }
      next if cands.empty?
      conv = t.split('::').map { |p| underscore(p) }.join('/')
      best = cands.min_by { |f, kind| [f == conv ? 0 : 1, kind == :module ? 1 : 0, self[f].lines] }
      return best[0] if best
    end
    nil
  end

  # The files an aggregate stands for, through nested aggregates.
  def leaves(f, seen = {})
    return [] if seen[f] || !self[f]
    seen[f] = true
    aggregate?(f) ? self[f].requires.flat_map { |r| leaves(r, seen) }.uniq : [f]
  end

  # Lines of code a file brings with its requires.
  def weight(f)
    @weight ||= {}
    @weight[f] ||= begin
      seen = {}
      todo = [f]
      until todo.empty?
        g = todo.pop
        next if seen[g] || !self[g]
        seen[g] = true
        todo.concat(self[g].requires)
      end
      seen.keys.sum { |g| self[g].lines }
    end
  end

  # For each name the test calls, the one file of `list` (through aggregates) that defines it and brings the least
  # code.
  def pick(list, names)
    ls = Array(list).flat_map { |f| leaves(f) }.uniq
    names.filter_map { |m| ls.select { |l| self[l].defs.include?(m) }.min_by { |l| weight(l) } }.uniq
  end

  # The files to inline for `roots`, in load order, and the libraries outside ActiveSupport they require. `before`
  # maps a file to files that must load ahead of it (found when CRuby misses a constant while the file loads).
  def closure(roots, names, before = {})
    order = []
    seen = {}
    exts = []
    visit = lambda do |f|
      if f.start_with?('ext:')
        exts << f.delete_prefix('ext:')
        next
      end
      next if seen[f]
      info = self[f] or next
      seen[f] = true
      if aggregate?(f)
        pick(f, names).each { |r| visit.(r) }
      else
        before.fetch(f, []).each { |r| visit.(r) }
        info.requires.each { |r| visit.(r) }
        order << f
      end
    end
    roots.each { |r| visit.(r) }
    [order, exts.uniq]
  end
end

LITERALS = { RUBY_VERSION: RUBY_VERSION.inspect, RUBY_ENGINE: RUBY_ENGINE.inspect }.freeze
LIBS = Lib.new(LIB)

# One test method, ready to be put together with the library code it needs.
Case = Struct.new(:name, :roots, :explicit, :prelude, :klass, :run, :code)

def test_def?(n) = n.is_a?(Prism::DefNode) && n.receiver.nil? && n.name.to_s.start_with?('test_')

def test_block?(n)
  n.is_a?(Prism::CallNode) && n.receiver.nil? && n.name == :test && n.block.is_a?(Prism::BlockNode) &&
    n.arguments&.arguments&.size == 1 && n.arguments.arguments[0].is_a?(Prism::StringNode)
end

def test_class?(n) = n.is_a?(Prism::ClassNode) && stmts(n).any? { |d| test_def?(d) || test_block?(d) }

def hook_call?(n, hook)
  n.is_a?(Prism::CallNode) && n.receiver.nil? && n.name == hook
end

# The body of a hook (setup / teardown): text of its statements, `super` left out.
def hook_parts(cnode, hook)
  parts = []
  stmts(cnode).each do |d|
    if d.is_a?(Prism::DefNode) && d.name == hook && d.receiver.nil?
      parts.concat(stmts(d).reject { |s| s.is_a?(Prism::ForwardingSuperNode) || s.is_a?(Prism::SuperNode) }.map { |s| s.location.slice })
    elsif hook_call?(d, hook) && d.block.is_a?(Prism::BlockNode)
      parts.concat(stmts(d.block).map { |s| s.location.slice })
    elsif hook_call?(d, hook) && d.arguments
      parts.concat(d.arguments.arguments.grep(Prism::SymbolNode).map { |s| s.unescaped })
    end
  end
  parts
end

def helper?(d)
  return false if test_def?(d) || test_block?(d)
  return false if d.is_a?(Prism::DefNode) && d.receiver.nil? && %i[setup teardown].include?(d.name)
  return false if hook_call?(d, :setup) || hook_call?(d, :teardown)
  return false if d.is_a?(Prism::CallNode) && d.receiver.nil? && DSL_DROP.include?(d.name)
  true
end

def wrap_in(mods, text) = mods.reverse.inject(text) { |t, m| "module #{m}\n#{t}\nend" }

def extract(path)
  src = File.read(path, encoding: 'UTF-8')
  return [] unless src.valid_encoding?
  res = Prism.parse(src)
  return [] unless res.success?
  rel = path.delete_prefix("#{TEST_ROOT}/").delete_suffix('.rb')
  roots = []    # the file the test is named after: inlined whole
  explicit = [] # the files the test file requires: cut down to what each test calls
  prelude = [] # [names it defines, text]
  classes = {} # "A::B::C" => [mods, node]
  walk = lambda do |list, mods|
    list.each do |n|
      if require_call?(n)
        f = n.arguments.arguments[0].unescaped
        explicit << f if n.name == :require && LIBS.exist?(f) && !f.start_with?('active_support/testing')
      elsif test_class?(n)
        classes[(mods + [n.constant_path.location.slice]).join('::')] = [mods, n]
      elsif n.is_a?(Prism::ModuleNode) && stmts(n).any? { |d| test_class?(d) || d.is_a?(Prism::ModuleNode) }
        walk.(stmts(n), mods + [n.constant_path.location.slice])
      else
        nm = case n
             when Prism::ClassNode, Prism::ModuleNode then n.constant_path.location.slice.split('::').last.to_sym
             when Prism::DefNode then n.name
             when Prism::ConstantWriteNode then n.name
             end
        prelude << [nm, wrap_in(mods, n.location.slice)]
      end
    end
  end
  walk.(res.value.statements.body, [])
  by_name = rel.delete_suffix('_test').delete_suffix('_ext')
  roots << "active_support/#{by_name}" if LIBS.exist?("active_support/#{by_name}")
  explicit.uniq!

  out = []
  classes.each do |cpath, (mods, cnode)|
    # the chain of test classes of this file the class inherits from, root first
    chain = [[cpath, mods, cnode]]
    sup = cnode.superclass&.location&.slice
    while sup && !sup.match?(TEST_SUPER)
      key = classes.keys.find { |k| k == sup || k.end_with?("::#{sup}") }
      break unless key && chain.none? { |c, _, _| c == key }
      chain.unshift([key, *classes[key]])
      sup = classes[key][1].superclass&.location&.slice
    end
    setup = chain.flat_map { |_, _, n| hook_parts(n, :setup) }
    teardown = chain.flat_map { |_, _, n| hook_parts(n, :teardown) }
    used = Hash.new(0)
    stmts(cnode).each do |d|
      next unless test_def?(d) || test_block?(d)
      if test_def?(d)
        tname = d.name.to_s
        tdef = d.location.slice
      else
        tname = "test_#{d.arguments.arguments[0].unescaped.gsub(/\s+/, '_')}".gsub(/[^A-Za-z0-9_]/, '_')
        tname = "#{tname}_#{used[tname]}" if (used[tname] += 1) > 1
        body = d.block.body ? d.block.body.location.slice : ''
        tdef = "def #{tname}\n#{body}\nend"
      end
      # a superclass that is not the framework's is kept as written (another test class of the file, or a helper)
      classes_src = chain.map do |_, ms, n|
        sp = n.superclass&.location&.slice
        sp = nil if sp&.match?(TEST_SUPER)
        helpers = stmts(n).select { |x| helper?(x) }.map { |x| x.location.slice }
        own = []
        if n.equal?(cnode)
          own << 'public'
          own << "def setup\n#{setup.join("\n")}\nend" unless setup.empty?
          own << "def teardown\n#{teardown.join("\n")}\nend" unless teardown.empty?
          own << tdef
        end
        wrap_in(ms, "class #{n.constant_path.location.slice}#{sp ? " < #{sp}" : ''}\n#{(helpers + own).join("\n")}\nend")
      end.join("\n")
      run = "__t = #{cpath}.new\n#{setup.empty? ? '' : "__t.setup\n"}__t.#{tname}\n#{teardown.empty? ? '' : "__t.teardown\n"}"
      # the file's own definitions the test reaches by name, and its other top-level statements
      calls, consts = names_in(classes_src)
      want = (calls + consts).to_h { |x| [x, true] }
      keep = prelude.map { |nm, _| nm.nil? }
      loop do
        grew = false
        prelude.each_with_index do |(nm, text), i|
          next if keep[i] || !want[nm]
          keep[i] = grew = true
          c2, k2 = names_in(text)
          (c2 + k2).each { |x| want[x] = true }
        end
        break unless grew
      end
      pre = prelude.each_with_index.select { |_, i| keep[i] }.map { |(_, text), _| text }.join("\n")
      name = "#{rel.tr('/', '-')}__#{cpath.split('::').last}__#{tname}"
      code = [pre, classes_src].join("\n")
      out << Case.new(name, roots, explicit, pre, classes_src, run, code)
    end
  end
  out
end

# The program, and the line each inlined file starts at (to tell which file CRuby stopped in).
def assemble(order, exts, c)
  parts = [SHIM]
  exts.map { |e| STUB_ALIAS.fetch(e, e) }.uniq.each { |e| parts << STUBS[e] if STUBS[e] }
  starts = {}
  order.each do |f|
    starts[f] = parts.sum { |x| x.count("\n") + 1 } + 1
    parts << LIBS[f].body
  end
  starts[nil] = parts.sum { |x| x.count("\n") + 1 } + 1
  parts << c.prelude << c.klass << c.run
  [rewrite_asserts(parts.join("\n")), starts]
end

# The inlined file a line of the program belongs to (nil: the test's own code)
def file_at(starts, line)
  starts.select { |_, l| l <= line }.max_by { |_, l| l }&.first
end

# Put the program together, adding the files CRuby says are missing; [status, program, files, library lines, output]
def build_case(c, opt, dir)
  return ['skip_src', nil, [], 0, $&[0, 30]] if c.code =~ SKIP
  roots = c.roots.dup
  calls, = names_in(c.code)
  calls = calls.reject { |m| BUILTIN_NAMES.include?(m) }
  roots |= LIBS.pick(c.explicit, calls)
  # ActiveSupport's constants the test names with a path (ActiveSupport::Inflector), or by a top-level name
  # ActiveSupport defines (HashWithIndifferentAccess)
  each_node(Prism.parse(c.code).value) do |n|
    next unless n.is_a?(Prism::ConstantPathNode) || n.is_a?(Prism::ConstantReadNode)
    full = n.location.slice.delete_prefix('::')
    next unless full.start_with?('ActiveSupport::') || (n.is_a?(Prism::ConstantReadNode) && LIBS.const_index.key?(full))
    f = LIBS.const_feature(full)
    roots |= [f] if f
  end
  prog = nil
  r1 = nil
  re = nil
  st = nil
  order = []
  before = {}
  12.times do
    order, exts = LIBS.closure(roots, calls, before)
    lines = order.sum { |f| LIBS[f].lines }
    return ['too_big', nil, order, lines, nil] if lines > opt[:max_lines]
    prog, starts = assemble(order, exts, c)
    path = File.join(dir, 'prog.rb')
    File.write(path, prog)
    r1, re, st = EMI.run([*EMI::RUBY, path], 20)
    break if st == :timeout || st.success?
    # the file CRuby stopped in (the first line of the backtrace in the program), if it is an inlined one
    at = re[/prog\.rb:(\d+):/, 1]&.to_i
    within = at && file_at(starts, at)
    done = within ? before.fetch(within, []) : roots
    add =
      if re =~ /uninitialized constant ([A-Z][\w:]*)/
        LIBS.const_feature($1, done + [within].compact)
      elsif re =~ /undefined (?:local variable or )?method '([^']+)'/
        LIBS.method_index[$1.to_sym].reject { |f| done.include?(f) || f == within }
            .min_by { |f| [f.include?('core_ext') ? 0 : 1, LIBS.weight(f)] }
      end
    warn "#{c.name}: #{re.lines.first.to_s.strip[0, 120]} in #{within.inspect} -> #{add.inspect}" if ENV['RAILS_SEEDS_DEBUG']
    break unless add
    if within
      (before[within] ||= []) << add
    else
      roots = [add] + (roots - [add])
    end
  end
  lines = order.sum { |f| LIBS[f].lines }
  return ['ruby_timeout', prog, order, lines, nil] if st == :timeout
  return ['ruby_fail', prog, order, lines, re.lines.grep(/Error|error/).first.to_s.sub(/\A.*?:\d+:in /, '')[0, 90]] unless st.success?
  return ['ruby_no_assert', prog, order, lines, nil] unless r1 =~ /^ok /
  return ['ruby_ng', prog, order, lines, nil] if r1 =~ /^NG /
  return ['skip_harness', prog, order, lines, $&[0, 30]] if prog =~ EMI::SKIP_SRC
  r2, = EMI.run([*EMI::RUBY, File.join(dir, 'prog.rb')], 20)
  return ['ruby_nondet', prog, order, lines, nil] if r1 != r2
  ['ruby_ok', prog, order, lines, r1]
end

files = Dir.glob(File.join(opt[:rails], opt[:tests])).sort
cases = files.flat_map { |f| extract(f) }
cases = cases.select { |c| c.name.match?(Regexp.new(opt[:only])) } if opt[:only]
cases = cases.uniq(&:name)
cases = cases.first(opt[:limit]) if opt[:limit]
seeds_dir = File.join(opt[:out], 'seeds')
failing_dir = File.join(opt[:out], 'failing')
FileUtils.mkdir_p([seeds_dir, failing_dir])
LIBS.method_index
LIBS.const_index

work = opt[:keep] || Dir.mktmpdir('rails-seeds')
stats = Hash.new(0)
rows = []
lock = Mutex.new
q = Queue.new
cases.each { |c| q << c }
Array.new(opt[:jobs]) do
  Thread.new do
    while (c = (q.pop(true) rescue nil))
      name = c.name.gsub(/[^A-Za-z0-9_.-]/, '_')
      d = File.join(work, name)
      FileUtils.mkdir_p(d)
      order = []
      lines = 0
      status =
        begin
          status, prog, order, lines, info = build_case(c, opt, d)
          if status != 'ruby_ok'
            info ? "#{status} #{info.inspect}" : status
          else
            expected = info
            path = File.join(d, 'prog.rb')
            _, ce, cs = EMI.run([opt[:spinel], path, '-o', File.join(d, 'bin')], 180)
            spinel_out = nil
            st =
              if cs == :timeout then 'compile_timeout'
              elsif !cs.success?
                spinel_out = ce
                ce =~ / error: |C compilation failed/ ? 'build_fail' : (ce =~ /Segmentation|signal|core dumped/i || cs.signaled? ? 'compiler_crash' : 'refused')
              else
                so, se, ss = EMI.run([File.join(d, 'bin')], 20)
                spinel_out = "#{so}#{se}"
                if ss == :timeout then 'run_timeout'
                elsif so == expected then 'seed'
                elsif ss.signaled? then 'run_crash'
                else 'spinel_mismatch'
                end
              end
            if st == 'seed'
              File.write(File.join(seeds_dir, "#{name}.rb"), prog)
              File.write(File.join(seeds_dir, "#{name}.rb.expected"), expected)
            elsif st != 'refused' && st != 'compile_timeout'
              File.write(File.join(failing_dir, "#{name}.rb"), prog)
              File.write(File.join(failing_dir, "#{name}.rb.expected"), expected)
              File.write(File.join(failing_dir, "#{name}.rb.spinel"), spinel_out.to_s)
            elsif st == 'refused'
              File.write(File.join(failing_dir, "#{name}.rb.refused"), spinel_out.to_s[0, 2000])
            end
            st
          end
        rescue StandardError => e
          "tool_error #{e.class}: #{e.message[0, 60]}"
        ensure
          FileUtils.rm_rf(d) unless opt[:keep]
        end
      lock.synchronize do
        stats[status.split(' ').first] += 1
        rows << [name, status, order.join(','), lines]
        $stderr.print '.' if rows.size % 20 == 0
      end
    end
  end
end.each(&:join)
FileUtils.rm_rf(work) unless opt[:keep]
$stderr.puts
File.write(File.join(opt[:out], 'stats.tsv'), rows.sort.map { |r| r.join("\t") + "\n" }.join)
puts "files=#{files.size} test_methods=#{cases.size} " + stats.sort.map { |k, v| "#{k}=#{v}" }.join(' ')
