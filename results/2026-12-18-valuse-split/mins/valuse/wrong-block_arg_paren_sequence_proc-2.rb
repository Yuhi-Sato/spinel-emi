h = {a: 1}
p h.each_with_object([], &(1; (proc { |kv, m| m << kv }).tap { }))
