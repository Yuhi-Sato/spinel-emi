# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../tools/fingerprint'

# tools/fingerprint.rb: the one-step rewritings it tries, and the marks it reads with a fake compiler.
class FingerprintTest < Minitest::Test
  def rewritten(source)
    EMI::Fingerprint.new(source, spinel: 'none').edits.map { |kind, on, edit| [kind, on, EMI.splice(source, [edit])] }
  end

  def test_drops_a_block
    assert_includes rewritten('p [1].length { 2 }'), [:block, 'length', 'p [1].length ']
  end

  def test_keeps_the_last_of_a_sequence
    assert_includes rewritten('p((1; 2))'), [:sequence, 'p', 'p((2))']
  end

  def test_calls_directly_what_send_and_a_method_object_call
    assert_includes rewritten('p [1].send(:first, 1)'), [:send, 'first', 'p [1].first(1)']
    assert_includes rewritten('p [1].method(:first).call(1)'), [:method_object, 'first', 'p [1].first(1)']
  end

  def test_picks_one_of_a_mixed_array
    assert_includes rewritten('p [1, nil][0]'), [:mixed, 'integer', 'p (1)']
  end

  def test_runs_the_body_without_its_condition
    assert_includes rewritten("if ARGV.empty?\n  p 1\nend"), [:condition, 'p', '(p 1)']
  end

  # A compiler that answers wrong for a program with a block, and gives C that names what it read.
  def with_compiler
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'spinel')
      File.write(path, <<~SH)
        #!/bin/sh
        block=$(grep -c '{' "$1")
        if [ "$2" = -S ]; then
          [ $block = 0 ] && echo 'sp_plain(1); sp_both(1);' || echo 'sp_slow(1); sp_both(1);'
          exit 0
        fi
        if [ $block = 0 ]; then printf '#!/bin/sh\\necho 1\\n' > "$3"
        else printf '#!/bin/sh\\necho "undefined method '"'zork'"' for an instance of Widget (NoMethodError)" >&2\\nexit 1\\n' > "$3"; fi
        chmod +x "$3"
      SH
      File.chmod(0o755, path)
      yield path
    end
  end

  def test_marks
    with_compiler do |spinel|
      print_of = EMI::Fingerprint.new("class Widget; end\np [1].length { 2 }\n", spinel: spinel).take.to_h
      assert_equal :raise, print_of[:tier]
      assert_includes print_of[:marks][:error], "message undefined method 'zork' for an instance of OWN (NoMethodError)"
      assert_includes print_of[:marks][:cure], 'block length'
      assert_equal %w[+sp_slow -sp_plain], print_of[:marks][:code]
      assert_includes print_of[:marks][:shape], 'length > block'
      assert_includes print_of[:marks][:sense], 'Array#length'
    end
  end

  def test_nothing_for_a_program_spinel_gets_right
    with_compiler { |spinel| assert_nil EMI::Fingerprint.new("p [1].length\n", spinel: spinel).take }
  end
end
