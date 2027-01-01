# Take the fingerprint of a bug: what tells its cause from another's, read from the reduced program and two compilers.
#
# ruby tools/fingerprint.rb [--spinel PATH] [--stress] CASE... > fingerprints.jsonl
#
# CASE is a Ruby program, or a case directory (its min.rb, else its mutant.rb). Prints one JSON object per case, the
# input of tools/group.rb. Five sets of marks:
#
#   error  how Spinel failed: the tier, and the message without the program's own names and the numbers
#   cure   the edits that make Spinel right while CRuby prints the same: dropping a block, a later def, a wrapping `if`,
#          calling a method directly instead of through `send`. Each is the mutation that made the bug, found again from
#          the reduced program alone, so a bug with no original program has them too.
#   code   how the C of the program differs from the C of its cured forms: the runtime functions on one side only
#   sense  what the builtin calls are made on, however the program is spelled: the class CRuby sees at run time, and
#          whether Spinel holds the value boxed (its type is untyped); and what a cure changes of that
#   shape  the syntax of the program: what each node stands in, and the builtin methods it calls
require 'set'
require 'tmpdir'
require_relative '../lib/harness'

module EMI
  class Fingerprint
    SENDS = %i[send __send__ public_send].freeze
    # A cure of one of these forms says more than a deletion, so it is listed first.
    MAX_EDITS = 60

    attr_reader :marks, :cures

    def initialize(source, spinel:, stress: false)
      @source = source
      @spinel = spinel.include?("/") ? File.expand_path(spinel) : spinel
      @stress = stress
      @root = Prism.parse(source).value
      @own = own_names
      @marks = { error: Set[], cure: Set[], code: Set[], sense: Set[], shape: Set[] }
      @cures = []
    end

    def to_h = { tier: @tier, marks: @marks.transform_values { |set| set.to_a.sort }, cures: @cures }

    # Answers self, or nil when Spinel agrees with CRuby on the program.
    def take
      Dir.mktmpdir('emi-fingerprint') do |dir|
        @dir = dir
        out, _, status = cruby(@source)
        return nil if status == :timeout || !status.success?
        @expected = out
        @tier, message = spinel(@source)
        return nil if @tier == :right
        read_error(message)
        read_shape
        read_sense
        read_cures
      end
      self
    end

    # [[kind, builtin method or node it touches, edit]...] of every one-step rewriting of the program.
    def edits
      found = []
      walk(@root) do |node, parents|
        case node
        when Prism::StatementsNode
          node.body.each { |s| found << [:delete, label(s), [s.location.start_offset, s.location.length, 'nil']] }
        when Prism::CallNode then call_edits(node, found)
        when Prism::ParenthesesNode
          body = node.body
          if body.is_a?(Prism::StatementsNode) && body.body.size > 1
            found << [:sequence, label(above(parents)), put(node, "(#{body.body.last.slice})")]
          end
        when Prism::IfNode
          then_part, else_part = node.statements, node.respond_to?(:subsequent) ? node.subsequent : node.consequent
          found << [:condition, label(then_part), put(node, grouped(then_part))] if then_part
          found << [:condition, label(else_part.statements), put(node, grouped(else_part.statements))] if else_part.is_a?(Prism::ElseNode) && else_part.statements
        when Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode, Prism::BeginNode
          kind = node.is_a?(Prism::BeginNode) ? :begin : :condition
          # the begin of a def or a class with a rescue has no keyword of its own
          next if node.is_a?(Prism::BeginNode) && !node.begin_keyword_loc
          found << [kind, label(node.statements), put(node, grouped(node.statements))] if node.statements
        when Prism::OrNode then found << [:either, label(node.left), put(node, node.left.slice)]
        when Prism::AndNode then found << [:either, label(node.right), put(node, node.right.slice)]
        when Prism::BreakNode
          found << [:break, label(parents.reverse.find { |n| n.is_a?(Prism::CallNode) }), [node.keyword_loc.start_offset, 5, 'next']]
        end
      end
      found.uniq { |_, _, edit| edit }
    end

    private

    # What a node stands in, past the lists that only hold it.
    def above(parents) = parents.reverse.find { |n| !n.is_a?(Prism::StatementsNode) && !n.is_a?(Prism::ArgumentsNode) }

    def put(node, text) = [node.location.start_offset, node.location.length, text]

    def grouped(statements) = "(#{statements&.slice || 'nil'})"

    def call_edits(node, found)
      name = node.name
      first = node.arguments&.arguments&.first
      if node.block.is_a?(Prism::BlockNode)
        block = node.block
        found << [:block, label(node), [block.location.start_offset, block.location.length, '']]
        found << [:in_block, label(block.body), put(node, grouped(block.body))] if block.body.is_a?(Prism::StatementsNode)
      end
      if SENDS.include?(name) && first.is_a?(Prism::SymbolNode) && first.unescaped.match?(/\A\w+[?!]?\z/) && node.message_loc
        rest = node.arguments.arguments.drop(1).map(&:slice).join(', ')
        on = node.receiver ? "#{node.receiver.slice}." : ''
        found << [:send, builtin(first.unescaped), put(node, "#{on}#{first.unescaped}(#{rest})#{node.block && " #{node.block.slice}"}")]
      end
      inner = node.receiver
      if name == :call && inner.is_a?(Prism::CallNode) && inner.name == :method && inner.arguments&.arguments&.first.is_a?(Prism::SymbolNode)
        direct = inner.arguments.arguments.first.unescaped
        on = inner.receiver ? "#{inner.receiver.slice}." : ''
        args = node.arguments&.slice
        found << [:method_object, builtin(direct), put(node, "#{on}#{direct}(#{args})#{node.block && " #{node.block.slice}"}")]
      end
      if node.safe_navigation?
        found << [:safe_navigation, builtin(name), [node.call_operator_loc.start_offset, 2, '.']]
      end
      return unless name == :[] && inner.is_a?(Prism::ArrayNode)
      inner.elements.each { |element| found << [:mixed, label(element), put(node, "(#{element.slice})")] }
    end

    def read_cures
      failing = nil
      edits.first(MAX_EDITS).each do |kind, on, edit|
        text = EMI.splice(@source, [edit])
        next if text == @source || !Prism.parse(text).success?
        out, _, status = cruby(text)
        next if status == :timeout || !status.success? || out != @expected
        next unless spinel(text).first == :right
        @cures << { kind: kind, on: on, program: text }
        @marks[:cure] << "#{kind}" << "#{kind} #{on}"
        unboxed(text).each { |on| @marks[:sense] << 'cure unboxes' << "cure unboxes #{on}" }
        failing ||= calls(@source)
        cured = calls(text)
        (failing - cured).each { |f| @marks[:code] << "+#{f}" }
        (cured - failing).each { |f| @marks[:code] << "-#{f}" }
      end
    end

    # The runtime functions the C calls, without the names that come from the program.
    def calls(source)
      file = write(source)
      out, = EMI.run([@spinel, file, '-S'], 60)
      out.to_s.scrub.scan(/\b(sp_\w+)\s*\(/).flatten.to_set.reject { |f| f.split('_').any? { |part| @own.include?(part) } }.to_set
    end

    def read_error(message)
      @marks[:error] << "tier #{@tier}"
      line = error_line(message) or return
      text = plain(line)
      @marks[:error] << "message #{text}"
      @marks[:error] << "form #{text.gsub(/'[^']*'/, "'_'").gsub(/\b(?:for|of|into|to|class|module|an instance of) [A-Z][\w:]*(?:\[\w+\])?/) { |s| s[/\A[a-z ]+/] + '_' }}"
      text.scan(/'([^']*)'/) { |(name)| @marks[:error] << "names #{name}" }
    end

    def error_line(message)
      lines = message.to_s.scrub.lines.map(&:strip)
      lines.grep(/ error: /).first&.split(' error: ', 2)&.last ||
        lines.grep(/\([A-Z][\w:]*\)\z/).first&.sub(/\A\S*?:\d+:(?:in [^:]*: )?\s*/, '') ||
        lines.grep(/\Aspinel: \S+\.rb:\d+/).reject { |l| l.include?('warning:') }.first&.sub(/\Aspinel: \S+?:[\d:]+\s*/, '') ||
        lines.grep(/SPINEL_GC_VERIFY/).first
    end

    def plain(text)
      text.tr('‘’`', "'''").gsub(/\b[a-zA-Z_]\w*/) { |w|
        next w unless @own.include?(w) || w.split('_').any? { |part| @own.include?(part) } || w.match?(/\A_?[a-z]+_?\d+\z/)
        w.start_with?('sp_') ? 'sp_OWN' : 'OWN'
      }.gsub(/\d+/, 'N')
    end

    # A node and the node it stands in; a builtin method under its name, the program's own under `own`.
    def read_shape
      walk(@root) do |node, parents|
        next if node.is_a?(Prism::StatementsNode) || node.is_a?(Prism::ArgumentsNode) || node.is_a?(Prism::ProgramNode)
        @marks[:shape] << "#{label(above(parents))} > #{label(node)}"
        @marks[:shape] << "calls #{node.name}" if node.is_a?(Prism::CallNode) && label(node) != 'own'
        @marks[:shape] << "names #{node.name}" if node.is_a?(Prism::ConstantReadNode) && !@own.include?(node.name.to_s)
        @marks[:shape] << "redefines #{node.name}" if node.is_a?(Prism::DefNode) && builtin(node.name) != 'own'
      end
    end

    # Writes, for each builtin call of the program, its line, its name and what it is called on.
    TRACE = <<~'RUBY'
      out, prog = ARGV.shift(2)
      seen = {}
      kind = lambda do |object|
        from = (Module === object ? object.ancestors : Kernel.instance_method(:class).bind_call(object).ancestors) rescue next
        base = from.find { |m| Module === m && BUILT.include?(m) } or next
        next 'own' if base == Object || base == Kernel || base == BasicObject
        Module === object ? "class #{base}" : base.to_s
      end
      BUILT = ObjectSpace.each_object(Module).to_a.to_h { |m| [m, true] }.compare_by_identity
      trace = TracePoint.new(:c_call, :call) do |t|
        line = t.path == prog ? t.lineno : (t.path.start_with?('<internal:') && caller_locations.find { |l| l.path == prog }&.lineno)
        next unless line && (t.event == :c_call || t.path != prog)
        on = kind.call(t.self)
        seen[[line, t.method_id, on]] = true if on
      end
      at_exit { trace.disable; File.write(out, seen.keys.map { |k| k.join("\t") }.join("\n")) }
      trace.enable
      load prog
    RUBY

    def read_sense
      calls_made.each do |name, on, boxed|
        @marks[:sense] << "on #{on}#{boxed}" << "on #{on[/\Aclass|\A.*/]}#{boxed}" << "#{on}##{name}#{boxed}"
        @marks[:sense] << "reopened #{on}#{boxed}" if @reopened.include?(on.delete_prefix('class '))
      end
    end

    # [[method, what it is called on, ' boxed' or '']...] of the builtin calls that run, but those on ARGV, whose size
    # only guards code that must not run.
    def calls_made
      file = write(@source)
      tracer, out = File.join(@dir, 'trace_wrapper.rb'), File.join(@dir, 'trace.tsv')
      File.write(tracer, TRACE)
      EMI.run([*RUBY, tracer, out, file], 20)
      seen = File.exist?(out) ? File.readlines(out, chomp: true).map { |l| l.split("\t") }.group_by { |line, name, _| [line.to_i, name] } : {}
      types = types_of(@source)
      @reopened = Set[]
      found = []
      walk(@root) do |node, _|
        @reopened << node.constant_path.slice if node.is_a?(Prism::ClassNode) && Object.const_defined?(node.constant_path.slice) rescue nil
        next unless node.is_a?(Prism::CallNode) && node.receiver && !node.slice.start_with?('ARGV')
        # The line CRuby gives a call is that of its name.
        at = (node.message_loc || node.location).start_line
        boxed = types[span(node.receiver)] == 'untyped' ? ' boxed' : ''
        seen[[at, node.name.to_s]]&.each { |_, name, on| found << [name, on, boxed] unless on == 'own' }
      end
      found.uniq
    end

    def span(node) = node.location.then { |l| [l.start_line, l.start_column, l.end_line, l.end_column] }

    def types_of(source)
      file = write(source)
      json = file.sub(/rb\z/, 'types.json')
      File.delete(json) if File.exist?(json)
      EMI.run([@spinel, file, '--emit-types', '-o', json], 60, chdir: @dir)
      return {} unless File.exist?(json)
      JSON.parse(File.read(json))['types'].to_h { |t| [t.values_at('line', 'col', 'end_line', 'end_col'), t['rbs']] }
    rescue JSON::ParserError
      {}
    end

    # The types of the receivers that are boxed in the program and no longer in its cured form, paired by method name.
    def unboxed(cured)
      before = (@receivers ||= receivers(@source))
      receivers(cured).flat_map { |name, types| before[name].to_a.include?('untyped') ? types - ['untyped'] - before[name] : [] }
                      .map { |t| t[/\A[\w:]+/] }.uniq
    end

    def receivers(source)
      types = types_of(source)
      found = Hash.new { |h, k| h[k] = [] }
      walk(Prism.parse(source).value) do |node, _|
        next unless node.is_a?(Prism::CallNode) && node.receiver
        type = types[span(node.receiver)]
        found[node.name] |= [type] if type
      end
      found
    end

    def label(node)
      case node
      when nil then 'none'
      when Prism::StatementsNode then node.body.size == 1 ? label(node.body.first) : 'statements'
      when Prism::ProgramNode then 'top'
      when Prism::CallNode then builtin(node.name)
      when Prism::DefNode then node.receiver ? 'def self' : 'def'
      else node.type.to_s.delete_suffix('_node')
      end
    end

    BUILTIN = (ObjectSpace.each_object(Module).select { |m| m.name && !m.name.start_with?('EMI', 'Prism', 'RubyVM', 'Gem') }
      .flat_map { |m| m.instance_methods(false) + m.private_instance_methods(false) + m.singleton_methods(false) }).to_set.freeze

    def builtin(name) = BUILTIN.include?(name.to_sym) ? name.to_s : 'own'

    # The classes, methods and variables the program makes, but no name a builtin has.
    def own_names
      names = Set[]
      walk(@root) do |node, _|
        case node
        when Prism::ClassNode, Prism::ModuleNode then names << node.constant_path.slice.split('::').last
        when Prism::ConstantWriteNode, Prism::LocalVariableWriteNode, Prism::RequiredParameterNode then names << node.name.to_s
        when Prism::DefNode then names << node.name.to_s
        end
      end
      names.reject { |n| BUILTIN.include?(n.to_sym) || n.size < 2 || Object.const_defined?(n) rescue false }.to_set
    end

    def walk(node, parents = [], &block)
      yield node, parents
      node.compact_child_nodes.each { |child| walk(child, parents + [node], &block) }
    end

    def write(source)
      @count = @count.to_i + 1
      File.join(@dir, 't.rb').tap { |f| File.write(f, source) }
    end

    def cruby(source)
      EMI.run([*RUBY, write(source)], 20)
    end

    # [tier, what Spinel or the program said]
    def spinel(source)
      file = write(source)
      bin = File.join(@dir, "t#{@count}")
      _, said, status = EMI.run([@spinel, *(@stress ? ['--cc=clang'] : []), file, '-o', bin], 120)
      return [:compile_timeout, ''] if status == :timeout
      unless File.exist?(bin)
        return [said.to_s.scrub.match?(/^spinel: \S+\.rb:\d+:/) && !said.include?(' error: ') ? :refused : :build, said]
      end
      out, err, ran = EMI.run([bin], 15, env: @stress ? GC_STRESS : {})
      tier = if ran == :timeout then :timeout
             elsif ran.signaled? then :crash
             elsif ran.success? && out == @expected then :right
             elsif ran.success? then :wrong
             else :raise
             end
      [tier, err]
    ensure
      File.delete(bin) if bin && File.exist?(bin)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  stress = !args.delete('--stress').nil?
  spinel = (at = args.index('--spinel')) ? args.slice!(at, 2).last : EMI.default_spinel
  abort 'usage: ruby tools/fingerprint.rb [--spinel PATH] [--stress] CASE...' if args.empty? || spinel.nil?
  args.each do |path|
    file = path
    if File.directory?(path)
      file = %w[min.rb mutant.rb].map { |f| File.join(path, f) }.find { |f| File.exist?(f) } or abort "no program in #{path}"
    end
    begin
      print_of = EMI::Fingerprint.new(File.read(file), spinel: spinel, stress: stress).take
    rescue StandardError => e
      next warn("#{path}: no fingerprint: #{e.class}: #{e.message.lines.first}")
    end
    next warn("#{path}: Spinel agrees with CRuby") unless print_of
    puts JSON.generate({ case: path, size: File.size(file) }.merge(print_of.to_h))
  end
end
