def count_words(text)
  counts = Hash.new(0)
  text.split.each { |w| counts[w] += 1 }
  counts
end

def top(counts, n)
  counts.sort_by { |w, c| [-c, w] }.first(n)
end

def unused_helper(x)
  x * 2
end

words = "a b a c b a"
c = count_words(words)
top(c, 2).each do |w, n|
  puts "#{w}: #{n}"
end
x = 0
5.times { |i| x += i if i.odd? }
p x
