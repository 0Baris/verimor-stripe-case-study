module Api
  module V1
    class SmsTemplatesController < BaseController
      def index
        templates = Sms::Template::EVENT_TYPES.each_key.map do |event_type|
          SmsTemplateRepository.find_by_event_type(business: current_business, event_type:)
        end.compact
        render json: {
          sender: current_business.sms_sender_name,
          templates: templates.map { |template| PortalApiPayloads.template(template) },
        }
      end

      def update
        result = SmsTemplatesBulkUpsert.call(
          business: current_business,
          sender: template_params[:sender],
          templates: template_params.fetch(:templates),
        )

        render json: {
          sender: current_business.reload.sms_sender_name,
          templates: result.templates.map { |template| PortalApiPayloads.template(template) },
        }
      end

      private

      def template_params
        params.permit(:sender, templates: {}).tap do |permitted|
          permitted.require(:sender)
          permitted.require(:templates)
        end
      end
    end
  end
end
