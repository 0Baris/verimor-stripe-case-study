require "sidekiq/api"
require "set"

class SmsJobPresence
  def self.call(job_id)
    return false if job_id.blank?

    present_ids([ job_id ]).include?(job_id)
  end

  def self.present_ids(job_ids)
    ids = job_ids.compact.to_set
    return Set.new if ids.empty?

    present = Set.new
    Sidekiq::Queue.new(Sms::Provider::QUEUE).each { |job| present << job.jid if ids.include?(job.jid) }
    collect_from_sorted_set(Sidekiq::RetrySet.new, ids, present)
    collect_from_sorted_set(Sidekiq::ScheduledSet.new, ids, present)
    collect_from_work_set(ids, present)
    present
  rescue RedisClient::Error => error
    report_redis_failure(error)
    ids
  end

  def self.collect_from_sorted_set(set, ids, present)
    set.each { |job| present << job.jid if ids.include?(job.jid) }
  end
  private_class_method :collect_from_sorted_set

  def self.collect_from_work_set(ids, present)
    Sidekiq::WorkSet.new.each do |_process_id, _thread_id, work|
      payload = work.payload
      payload = JSON.parse(payload) if payload.is_a?(String)
      job_id = payload["jid"]
      present << job_id if ids.include?(job_id)
    end
  end
  private_class_method :collect_from_work_set

  def self.report_redis_failure(error)
    return if Rails.env.test? || ENV["SENTRY_DSN"].blank?

    Sentry.capture_exception(error)
  end
  private_class_method :report_redis_failure
end
