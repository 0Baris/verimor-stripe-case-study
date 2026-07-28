class PortalRegistration
  def self.call(attributes)
    new(attributes).call
  end

  def initialize(attributes)
    @attributes = attributes
  end

  def call
    BusinessRegistration.call(@attributes)
  end
end
