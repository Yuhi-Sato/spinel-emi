def emi_y(v) = yield(v)
def label
  emi_y(yield.to_s) { |emi_v| emi_v }
end
p label { next 2**{ k: 70, j: [] }[:k] }
