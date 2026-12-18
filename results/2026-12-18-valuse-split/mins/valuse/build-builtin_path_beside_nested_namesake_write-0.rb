module Reports
  module Process
  end
end
begin
  (p Process::Y).tap { }
rescue NameError => e
end
