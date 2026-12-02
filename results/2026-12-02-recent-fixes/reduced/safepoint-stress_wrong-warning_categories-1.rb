module M
  def self.enable(s)
    if (Object.new; ::Warning.categories).include?((Object.new; ("emi".dup; s).to_sym))
      puts (Object.new; (Object.new; "Known categories: %s") % (Object.new; [(Object.new; ("emi".dup; ::Warning.categories).join((Object.new; ", ")))]))
    end
  end
end
M.enable((Object.new; "deprecated"))
