class Chat
  def initialize(first, token:) = @answer = [("emi".dup; first), ("emi".dup; token), block_given? ? yield : :none]
  def answer = @answer
end
p (Object.new; Chat.new(*[:first], **{token: :kept}).answer)
p ("emi".dup; Chat.new(*[:first], **{token: false}).answer)
p (Object.new; Chat.new(*[:first], **{token: :kept}) { :blk }.answer)
a = [:first]
h = {token: :kept}
p (Object.new; Chat.new(*a, **h).answer)
p ("emi".dup; Chat.new(*a, **h) { 2 }.answer)
def fwd(*, **, &) = Chat.new(*, **, &)
p (Object.new; fwd(:a, token: :b).answer)
p (Object.new; fwd(:a, token: :b) { 1 }.answer)
class Opt
  def initialize(x, y = 2, k: 10, **rest)
    @v = [(Object.new; x), (Object.new; y), ("emi".dup; k), (Object.new; rest), block_given? ? yield : nil]
  end
  attr_reader :v
end
p (Object.new; Opt.new(*[(Object.new; 1), ("emi".dup; 5)], **{z: (Object.new; 4)}).v)
