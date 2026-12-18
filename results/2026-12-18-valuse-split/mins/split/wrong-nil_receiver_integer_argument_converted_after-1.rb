$log = []
def stop(at)
  at < 0 ? nil : at
end
def show(label)
end
def show_emi1(label)
  r = begin
    yield.inspect
  rescue NoMethodError, TypeError => e
    "#{e.class} #{e.message}"
  end
  puts "#{label}: #{$log.join(" ")} -> #{r}"
end
class Pier
  def initialize(name, known) = (@name = name if known)
  def local(at)
  end
end
def param_slice(name, at) = name.slice(stop(at))
def local_gate(known, at)
end
def report(label, pier, name, known)
  [2, -1].each do |at|
    e = at < 0 ? "nil" : at.to_s
    show_emi1("#{label} param slice(#{e})") { param_slice(name, at) }
  end
end
def report_emi0(label, pier, name, known)
  [2, -1].each do |at|
  end
end
report("nil", Pier.new("Achasan", false), nil, false)
