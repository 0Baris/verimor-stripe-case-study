class StripeAppLinkCodeRepository
  class << self
    def all_for_business(business)
      StripeAppLinkCode.where(business_id: business.id)
    end

    def usable_for_business(business)
      all_for_business(business).usable
    end

    def find_for_business!(business, id)
      all_for_business(business).find(id)
    end

    def create!(business:, attributes: {})
      all_for_business(business).create!(attributes.merge(business_id: business.id))
    end

    def issue_for(business)
      prune_expired_and_used!

      Stripe::LinkCode::MAX_GENERATION_ATTEMPTS.times do
        raw_code = generate_code
        begin
          record = create!(
            business:,
            attributes: {
              token_digest: StripeAppLinkCode.digest(raw_code),
              expires_at: Stripe::LinkCode::TTL.from_now,
            },
          )
          invalidate_other_codes!(business:, except: record)
          return [ raw_code, record ]
        rescue ActiveRecord::RecordNotUnique
          next
        end
      end

      raise StripeIntegration::Errors.app_link_code_invalid
    end

    def lock_by_digest(token_digest)
      StripeAppLinkCode.lock.find_by(token_digest:)
    end

    def mark_used!(business:, link:, at: Time.current)
      ensure_business_scope!(link, business)
      link.update!(used_at: at)
      link
    end

    def destroy!(business:, link:)
      ensure_business_scope!(link, business)
      link.destroy!
    end

    def destroy_all_for_business!(business)
      all_for_business(business).delete_all
    end

    def transaction(&block)
      StripeAppLinkCode.transaction(&block)
    end

    private

    def generate_code
      length = Stripe::LinkCode::LENGTH
      format("%0#{length}d", SecureRandom.random_number(10**length))
    end

    def invalidate_other_codes!(business:, except:)
      all_for_business(business)
        .where(used_at: nil)
        .where.not(id: except.id)
        .update_all(used_at: Time.current, updated_at: Time.current)
    end

    def prune_expired_and_used!
      StripeAppLinkCode
        .where("expires_at <= :now OR used_at IS NOT NULL", now: Time.current)
        .delete_all
    end

    def ensure_business_scope!(link, business)
      raise ActiveRecord::RecordNotFound unless business && link.business_id == business.id
    end
  end
end
