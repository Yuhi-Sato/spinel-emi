class T
  alias rt respond_to?
end
p [T, "emi"][0].new.rt(:secret)
