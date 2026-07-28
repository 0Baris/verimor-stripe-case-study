module Portal
  class CheckoutSessionsController < WebApplicationController
    def create
      result = CheckoutSessionCreator.call(
        business: current_business,
        amount_cents: params.require(:amount_cents),
      )
      redirect_to result.session.url, allow_other_host: true
    rescue DomainException => error
      redirect_to root_path, alert: error.message
    end
  end
end
