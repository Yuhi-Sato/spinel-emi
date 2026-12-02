Tag = Struct.new(:label)
class Holder
  def put(key, value)
  end
end
class SplatHolder
  def initialize(rows) = @rows = rows
  def put_splat(key, vals) = instance_variable_get(:@rows).first.[]=(key, *vals)
  def rows = @rows
end
SplatRow = Struct.new((emi_w1 = :slot; emi_w1 = nil if ARGV.size > 99; emi_w1))
hs = SplatHolder.new([SplatRow.new(0)])
hs.put_splat(:slot, [Tag.new("from_splat")])
p [:splat_tag, hs.rows.first.slot.label]
