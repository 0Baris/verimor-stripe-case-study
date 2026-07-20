module Api
  module V1
    class SmsTemplatesController < ApplicationController
      def show
        template = current_business.sms_templates.find_by(event_type: :payment_succeeded)
        return render_not_found unless template

        render json: template_payload(template)
      end

      def update
        result = SmsTemplateUpsert.call(
          business: current_business,
          sender: template_params[:sender],
          message: template_params[:message],
        )

        render json: template_payload(result.template)
      end

      private

      def template_params
        params.require(:sms_template).permit(:sender, :message)
      end

      def template_payload(template)
        {
          sms_template: {
            sender: current_business.sms_sender_name,
            message: template.body,
            active: template.active,
          }
        }
      end

      def render_not_found
        raise Sms::Errors.template_not_found(details: { resource: "sms_template" })
      end
    end
  end
end
