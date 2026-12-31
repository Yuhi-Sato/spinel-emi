# EMI by decoy definitions: a method that ran gets another definition of its name, which must lose.
#
# Spinel collects the definitions of a name over the whole program and decides where each one takes effect. These edits
# add one more, with the same parameters and the answer `:emi_decoy`, that Ruby never calls:
#
#   over    `def m(a) S end`  ->  `def m(a); :emi_decoy; end; def m(a) S end`, written over at once (half of the time the
#                                 decoy is private)
#   again   `def m(a) S end`  ->  the decoy, the method, the decoy and the method again
#   alias   `def m(a) S end`  ->  `def m(a); :emi_decoy; end; alias emi_old m; def m(a) S end`
#   undef   `def m(a) S end`  ->  `def m(a); :emi_decoy; end; undef m; def m(a) S end`
#   attr    `def m(a) S end`  ->  `attr_reader :m; def m(a) S end`
#   above   the decoy in a module that the class includes (extends, for `def self.m`), in a new parent of the class, or
#           in class Object
#   below   the decoy in a child of the class, of which one instance is made
#
# Sites are `def`s that stand first on their line, on lines that CRuby's line coverage says ran. A program that shows
# the difference (`method_added`, `owner`, `ancestors`, `super`) prints something else in CRuby, and the check drops the
# mutant.
#
# ruby mutators/decoy.rb --limit 200 --mutants 3 [--mode mix|over|again|alias|undef|attr|above|below] [--jobs 4]
#   [--seed 1] [--out out/decoy]
require_relative '../lib/harness'

MODES = %w[over again alias undef attr above below].freeze

class DecoySites < Prism::Visitor
  Site = Struct.new(:node, :owner, :first) # first: the owner is the first `class C` of its name

  attr_reader :sites

  def initialize(cov, src)
    @cov = cov
    @src = src.b
    @sites = []
    @owners = []
    @seen = {}
    super()
  end

  def visit_class_node(n) = inside(n) { super }
  def visit_module_node(n) = inside(n) { super }
  def visit_singleton_class_node(n) = inside(n) { super }

  def visit_def_node(n)
    @sites << Site.new(n, *@owners.last) if @cov[n.location.start_line].to_i.positive? && first_on_line?(n) &&
                                            (n.receiver.nil? || n.receiver.is_a?(Prism::SelfNode))
    super
  end

  private

  def inside(n)
    name = n.is_a?(Prism::SingletonClassNode) ? nil : n.constant_path.slice
    @owners.push([n, name && !@seen[name]])
    @seen[name] = true
    yield
    @owners.pop
  end

  # Not `private def m`, whose answer another definition in front would take.
  def first_on_line?(n)
    from = n.location.start_offset
    line = from.zero? ? 0 : (@src.rindex("\n", from - 1) || -1) + 1
    @src[line...from].strip.empty?
  end
end

def decoy(node, on = nil) = "def #{on}#{node.name}(#{node.parameters&.slice}); :emi_decoy; end"

# [[description, edits], ...]: every way to make the edit `mode` at a site
def rewrites(mode, site, src)
  n = site.node
  on = 'self.' if n.receiver
  text = n.slice
  return [] if text.include?('<<') && mode == 'again' # a heredoc cannot be written twice on one line
  return [] if n.parameters&.slice.to_s.include?("\n")
  lead = ->(what, code) { [[what, [[n.location.start_offset, 0, "#{code}; "]]]] }
  fake = decoy(n, on)
  name = n.name
  case mode
  when 'over'
    lead['', fake] + lead[' private', on ? "#{fake}; private_class_method :#{name}" : "private #{fake}"]
  when 'again' then lead['', "#{fake}; #{text}; #{fake}"]
  when 'alias' then lead['', "#{fake}; #{on ? "class << self; alias emi_old #{name}; end" : "alias emi_old #{name}"}"]
  when 'undef' then lead['', "#{fake}; #{on ? "class << self; undef #{name}; end" : "undef #{name}"}"]
  when 'attr'
    return [] unless site.owner && name.match?(/\A[a-z_]\w*\z/)
    lead['', on ? "class << self; attr_reader :#{name}; end" : "attr_reader :#{name}"]
  when 'above' then text.include?('super') ? [] : above(site, src, on, lead)
  else below(site, fake)
  end
end

def above(site, src, on, lead)
  n, owner = site.node, site.owner
  return [] if owner.nil? || owner.is_a?(Prism::SingletonClassNode)
  ways = lead[' module', "module EmiD; #{decoy(n)}; end; #{on ? 'extend' : 'include'} EmiD"]
  ways << [' Object', [[after_comments(src), 0, "class Object; #{decoy(n)}; end\n"]]] unless n.name == :initialize
  return ways unless owner.is_a?(Prism::ClassNode) && site.first
  sup = owner.superclass
  from = owner.location.start_offset
  head = (sup || owner.constant_path).location.end_offset - from
  ways << [' parent', [[from, head, "class EmiP#{" < #{sup.slice}" if sup}; #{decoy(n, on)}; end; " \
                                    "class #{owner.constant_path.slice} < EmiP"]]]
end

def below(site, fake)
  owner = site.owner
  return [] unless owner.is_a?(Prism::ClassNode)
  [['', [[owner.location.end_offset, 0, "; class EmiS < #{owner.constant_path.slice}; #{fake}; end; EmiS.allocate"]]]]
end

# The place after the comments at the top (a magic comment must stay first).
def after_comments(src) = src.b[/\A(?:[ \t]*(?:#[^\n]*)?\n)*/n].bytesize

def mutate(src, rng, ctx, opt)
  raise ArgumentError, "unknown --mode #{opt[:mode]}" unless ['mix', *MODES].include?(opt[:mode])
  cov = ctx[:coverage]
  return nil unless cov
  res = Prism.parse(src)
  return nil unless res.success?
  v = DecoySites.new(cov, src)
  res.value.accept(v)
  modes = opt[:mode] == 'mix' ? MODES : [opt[:mode]]
  ways = modes.to_h { |m| [m, v.sites.flat_map { |s| rewrites(m, s, src).map { |what, es| [s.node, what, es] } }] }
              .reject { |_, l| l.empty? }
  mode = ways.keys.sample(random: rng)
  return nil unless mode
  node, what, edits = ways[mode].sample(random: rng)
  m = EMI.splice(src, edits)
  return nil unless Prism.parse(m).success?
  [m, ["#{mode}#{what} line #{node.location.start_line}: #{'self.' if node.receiver}#{node.name}"]]
end

if $0 == __FILE__
  opt = EMI.parse_opts(ARGV, mode: 'mix')
  opt[:out] ||= File.join(EMI::ROOT, 'out', "decoy-#{opt[:mode]}")
  EMI.drive(opt, 'decoy') { |src, rng, ctx| mutate(src, rng, ctx, opt) }
end
