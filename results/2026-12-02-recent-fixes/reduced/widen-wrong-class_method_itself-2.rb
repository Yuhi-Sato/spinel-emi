class C
end
class Sub < C
end
y = Sub.itself
k = [C, 2.5][0].class_eval { C }
p [:inherited, y, y.class]
