X = [Struct, []][0].new(:mem) do
end
p X.new(5).respond_to?(:q)
