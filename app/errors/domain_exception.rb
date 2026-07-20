class DomainException < StandardError
  attr_reader :code, :status, :details

  def initialize(code:, status:, message:, details: nil)
    super(message)
    @code = code
    @status = status
    @details = details
  end
end
