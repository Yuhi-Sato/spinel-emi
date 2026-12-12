module Validators
  class PresenceValidator
  end
  def self.validates_with(*args, &block)
    args.each do |klass|
    end
  end
end
Point = Struct.new(:x) do
  def initialize(x)
  end
end
class Wrapped
  def self.new(x, &pr) = "custom #{x} #{pr ? pr.call : "-"}"
end
kinds = { point: Point, wrapped: Wrapped }
blk = proc { "pr" }
pick = ->(k) { kinds[k] }
case ARGV.size when 99 then kinds = Wrapped.new([1, 2].each) end; p pick.(:wrapped).new(4, &blk)                # (the class's own self.new takes the block)
