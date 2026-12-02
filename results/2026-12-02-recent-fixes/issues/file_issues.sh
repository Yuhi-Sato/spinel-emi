#!/bin/bash
# File the drafts on matz/spinel with your own gh login. Run from this directory:
#   bash file_issues.sh          # prints the commands only
#   bash file_issues.sh --run    # files them
set -e
cd "$(dirname "$0")"
run() { if [ "$1" == --run ]; then shift; "$@"; else shift; printf "%q " "$@"; echo; fi; }
tail -n +2 01-gc-format-array-argument.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "The Array argument of \`String#%\` is collected while the receiver is built, when the receiver is a \`( ...; \"fmt\")\` expression" --body-file /tmp/spinel-issue-body.md
tail -n +2 02-yielder-yield-boxed.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Enumerator::Yielder#yield\` raises NoMethodError when the yielder is read back from an Array or a \`( ...; y)\` expression" --body-file /tmp/spinel-issue-body.md
tail -n +2 03-class-value-new-builtin.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`new\` on \`Random\`, \`BasicObject\` or \`Thread::SizedQueue\` held in a Class value raises NoMethodError" --body-file /tmp/spinel-issue-body.md
tail -n +2 04-class-value-name-with-singleton-name.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`name\` on a Class value raises NoMethodError when a program class defines its own \`self.name\`" --body-file /tmp/spinel-issue-body.md
tail -n +2 05-reopened-integer-method-boxed-bignum.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "A reopened \`Integer#bit_length\` is skipped for a Bignum read out of an Array or a Hash" --body-file /tmp/spinel-issue-body.md
tail -n +2 06-catch-throw-sum-build.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`1 + (x; throw(:z, 3))\` inside \`catch\`: the C does not build" --body-file /tmp/spinel-issue-body.md
tail -n +2 07-lazy-with-index-nilable-build.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`map\` on a \`lazy.with_index\` of Strings held in a local that may be nil: the C does not build" --body-file /tmp/spinel-issue-body.md
tail -n +2 09-kernel-module-function-boxed-kernel.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "A Kernel module function sent to a \`Kernel\` value that may be nil: \`public_send(:Array, x)\` raises \"private method\", \`send(:Array, x)\` answers nil" --body-file /tmp/spinel-issue-body.md
tail -n +2 10-send-private-kernel-method-boxed-integer.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`send(:Integer, \"18\")\` on an Integer read out of a mixed Array raises \"private method 'Integer' called\"" --body-file /tmp/spinel-issue-body.md
tail -n +2 11-method-defined-kernel-nilable.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Kernel.private_method_defined?(name)\` with a name that may be nil, and \`method_defined?\` on a \`Kernel\` value that may be nil, answer false for a method a \`module Kernel\` reopening defines" --body-file /tmp/spinel-issue-body.md
tail -n +2 12-struct-new-member-from-value.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Struct.new\` with a member name that is not a literal: \`new\` raises \"struct size differs\", and \`keyword_init:\` rejects the member" --body-file /tmp/spinel-issue-body.md
tail -n +2 13-struct-constant-from-array-loses-name.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "A Struct class assigned to a constant from \`[Struct.new(...), nil][0]\` has no name in \`inspect\`" --body-file /tmp/spinel-issue-body.md
tail -n +2 14-method-missing-super-args-lost.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`super(name, arg)\` in \`method_missing\` passes no arguments when the name is a parenthesized expression or an Array element" --body-file /tmp/spinel-issue-body.md
tail -n +2 15-builtin-module-and-class-methods-on-value.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "Methods of a builtin module or class held in a value raise: \`Math\` functions, \`IO\` / \`File\` constants by \`const_get\`, \`Process.const_defined?\`, \`class_eval\`" --body-file /tmp/spinel-issue-body.md
tail -n +2 16-enumerator-feed-nilable.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Enumerator#feed\` on an Enumerator in a local that may be nil raises NoMethodError" --body-file /tmp/spinel-issue-body.md
tail -n +2 17-initialize-clone-class-value.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`clone\` skips the program's \`initialize_clone\` for an instance made by \`new\` on a Class value" --body-file /tmp/spinel-issue-body.md
tail -n +2 18-map-range-from-array-nil-answer.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`map\` over a Range read out of an Array raises TypeError when the block answers nil" --body-file /tmp/spinel-issue-body.md
tail -n +3 08-comment-on-12994.md > /tmp/spinel-issue-body.md
run "$1" gh issue comment 12994 -R matz/spinel --body-file /tmp/spinel-issue-body.md
