$log = []
def stop(at)
end
def show(label)
  r = begin
    yield.inspect
  rescue NoMethodError, TypeError => e
    "#{e.class} #{e.message}"
  end
  puts "#{label}: #{$log.join(" ")} -> #{r}"
end
class Pier
  def initialize(name, known) = (@name = name if known)
  def bytes(at) = [@name, :emi][0].byteslice(stop(at))
end
def report(label, pier, name, known)
  [2, -1].each do |at|
    e = at < 0 ? "nil" : at.to_s
    show("#{label} byteslice(#{e})") { pier.bytes(at) }
  end
end
report("nil", Pier.new("Achasan", false), nil, false)
