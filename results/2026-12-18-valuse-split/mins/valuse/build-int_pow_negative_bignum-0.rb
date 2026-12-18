def show
  p yield
rescue => e
end
show { $emi_u0 = (2.pow(-(2**63))) }
