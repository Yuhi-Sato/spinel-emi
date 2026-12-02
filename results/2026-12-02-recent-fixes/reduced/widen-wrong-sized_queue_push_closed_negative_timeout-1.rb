def emi_id(v) = v
def closed_full
end
def closed_room
  s = emi_id(SizedQueue).new(1)
end
[-1, -0.5, 0, 0.0, 0r, nil, 0.01].each do |t|
  [closed_full, [closed_full, 1][0], closed_room, [closed_room, 1][0]].each do |s|
    begin
      p [t, s.push(2, timeout: t)]
    rescue => e
    end
  end
end
