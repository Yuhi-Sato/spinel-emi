def t(l)
  v = yield
rescue StandardError => e
  $stdout.puts("#{l} #{e.class} #{e.message}")
end
class Integer
end
t("int val") { x = [5, :emi][0].send(:Integer, "18"); x + 1 }
