def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
[true, false].each do |fz|
  e = RuntimeError.new("e")
  begin
    raise "outer"
  rescue
    begin
      raise e, cause: nil
    rescue
    end
    begin
      raise e
    rescue => caught
      p [fz, emi_id(caught.cause)&.message]
    end
  end
  begin
    begin
    end
  end
end
