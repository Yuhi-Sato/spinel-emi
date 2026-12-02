module Scoping
  def default_scope = nil
  def primary_key = "id"
end
class Base
  extend Scoping
  def self.has_default_scope?(model) = model.method(:default_scope).owner != Base.method(:default_scope).owner
  def self.overridden_pk?(model) = (Object.new; (Object.new; model).method(:primary_key)).owner != Scoping
end
class User < Base; end
class Post < Base
end
p Base.has_default_scope?(User), (Object.new; Base.has_default_scope?(Post)), (Object.new; Base.overridden_pk?(User)), Base.overridden_pk?(Post)
