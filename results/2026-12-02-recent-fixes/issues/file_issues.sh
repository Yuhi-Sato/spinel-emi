#!/bin/bash
# File the drafts on matz/spinel with your own gh login (01-07 are filed as #13450-#13456 and left out).
#   bash file_issues.sh          # prints the commands only
#   bash file_issues.sh --run    # files them
set -e
cd "$(dirname "$0")"
run() { if [ "$1" == --run ]; then shift; "$@"; else shift; printf "%q " "$@"; echo; fi; }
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
run "$1" gh issue create -R matz/spinel --title "Methods of a builtin module or class held in a value raise: \`Math\` functions, \`const_get\` of \`IO\` / \`File\` constants, \`Process.const_defined?\` / \`pid\`, \`Dir.glob\`, \`Data.define\`, \`class_eval\`, \`singleton_methods\`" --body-file /tmp/spinel-issue-body.md
tail -n +2 16-enumerator-feed-nilable.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Enumerator#feed\` on an Enumerator in a local that may be nil raises NoMethodError" --body-file /tmp/spinel-issue-body.md
tail -n +2 17-initialize-clone-class-value.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`clone\` skips the program's \`initialize_clone\` for an instance made by \`new\` on a Class value" --body-file /tmp/spinel-issue-body.md
tail -n +2 18-map-range-from-array-nil-answer.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`map\` over a Range read out of an Array raises TypeError when the block answers nil" --body-file /tmp/spinel-issue-body.md
tail -n +2 19-compiler-segfault-reopen-constant-from-call.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "The compiler segfaults on \`class A\` when \`A\` was assigned \`id(1).class\`" --body-file /tmp/spinel-issue-body.md
tail -n +2 20-class-value-frozen.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`frozen?\` on a Class or Module read out of an Array answers true" --body-file /tmp/spinel-issue-body.md
tail -n +2 21-object-const-defined-module-constant.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Object.const_defined?\` and \`Object.const_get\` find a constant of a module Object does not include (Comparable, Enumerable)" --body-file /tmp/spinel-issue-body.md
tail -n +2 22-symbol-compare-boxed-argument.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Symbol#<=>\` with a Symbol read out of a mixed Array answers nil" --body-file /tmp/spinel-issue-body.md
tail -n +2 23-safe-nav-on-cause-from-array-build.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`[c.cause, 1][0]&.message\` in a \`rescue => c\`: the C does not build" --body-file /tmp/spinel-issue-body.md
tail -n +2 24-struct-dig-boxed-index-build.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "\`Struct#dig\` with an Integer index read out of a mixed Array: the C does not build" --body-file /tmp/spinel-issue-body.md
tail -n +2 25-blockless-rindex-nilable-build.md > /tmp/spinel-issue-body.md
run "$1" gh issue create -R matz/spinel --title "Blockless \`rindex\` on an Array that may be nil: the C does not build" --body-file /tmp/spinel-issue-body.md
tail -n +3 08-comment-on-12994.md > /tmp/spinel-issue-body.md
run "$1" gh issue comment 12994 -R matz/spinel --body-file /tmp/spinel-issue-body.md
tail -n +3 26-comment-on-13452.md > /tmp/spinel-issue-body.md
run "$1" gh issue comment 13452 -R matz/spinel --body-file /tmp/spinel-issue-body.md
