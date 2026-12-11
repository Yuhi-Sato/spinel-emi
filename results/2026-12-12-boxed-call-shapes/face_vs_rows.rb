# Compare the boxed face table (types.c PolyFace) with the typed builtin rows (builtin_ops.c) on call shape.
root = ARGV[0]
require File.join(root, 'tools', 'builtin_row_gen.rb')
rows = BuiltinRowGen.rows
src = File.read(File.join(root, 'src/types.c'))
tbl = src[/ty_poly_face_tbl\[\] = \{(.*?)\n\};/m, 1]
face = tbl.scan(/\{"([^"]+)",\s*([A-Z_ |]+),\s*(-?\d+),\s*(-?\d+),\s*(-?\d+)\}/).map do |n, fl, mn, mx, b|
  { name: n, owners: fl.split('|').map(&:strip) & %w[PF_STRING PF_ARRAY PF_ENUM PF_HASH PF_RANGE PF_FRANGE PF_SRANGE],
    min: mn.to_i, max: mx.to_i, blk: b.to_i, last: fl.include?('PF_LAST') }
end
KINDS = { 'PF_ARRAY' => %w[BOP_ANY_ARRAY], 'PF_ENUM' => %w[BOP_ANY_ARRAY], 'PF_STRING' => %w[TY_STRING],
          'PF_HASH' => %w[BOP_ANY_HASH], 'PF_RANGE' => %w[TY_RANGE], 'PF_FRANGE' => %w[TY_FLOAT_RANGE],
          'PF_SRANGE' => %w[TY_STR_RANGE] }
def typed_ok(rs, argc, blk)
  rs.any? { |r| argc >= r.min && (r.max == 127 || argc <= r.max) &&
                (r.block == 'BF_ANY' || (r.block == 'BF_NONE' && !blk) || (r.block == 'BF_REQUIRED' && blk)) }
end
def face_ok(fs, argc, blk)
  fs.any? { |f| argc >= f[:min] && (f[:max] == -1 || argc <= f[:max]) &&
                (f[:blk] == -1 || (f[:blk] == 0 && !blk) || (f[:blk] == 1 && blk)) }
end
diffs = []
pairs = face.flat_map { |f| f[:owners].map { |o| [o, f[:name]] } }.uniq
pairs.each do |o, n|
  rs = rows.select { |r| KINDS.fetch(o).include?(r.kind) && r.name == n }
  next if rs.empty?
  fs = face.select { |f| f[:name] == n && f[:owners].include?(o) }
  shapes = (0..3).flat_map { |a| [[a, false], [a, true]] }
  only_typed = shapes.select { |a, b| typed_ok(rs, a, b) && !face_ok(fs, a, b) }
  only_face = shapes.select { |a, b| !typed_ok(rs, a, b) && face_ok(fs, a, b) }
  diffs << [o, n, only_typed, only_face] unless only_typed.empty? && only_face.empty?
end
fmt = ->(s) { s.map { |a, b| "#{a}#{b ? '+blk' : ''}" }.join(' ') }
puts "face rows #{face.size}, (owner, name) pairs #{pairs.size}, with typed rows #{pairs.count { |o, n| rows.any? { |r| KINDS.fetch(o).include?(r.kind) && r.name == n } }}"
puts "pairs whose accepted shapes differ: #{diffs.size}"
diffs.each { |o, n, t, f| puts format('%-10s %-16s typed only: %-28s face only: %s', o, n, fmt[t], fmt[f]) }
