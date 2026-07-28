# frozen_string_literal: true

require "rails_helper"

RSpec.describe SmsJobPresence, type: :service do
  it "recognizes a currently executing Sidekiq job" do
    work = instance_double(Sidekiq::Work, payload: { "jid" => "active-jid" })
    work_set = instance_double(Sidekiq::WorkSet)
    allow(work_set).to receive(:each).and_yield("process", "thread", work)
    allow(Sidekiq::WorkSet).to receive(:new).and_return(work_set)
    allow(Sidekiq::Queue).to receive(:new).and_return([])
    allow(Sidekiq::RetrySet).to receive(:new).and_return([])
    allow(Sidekiq::ScheduledSet).to receive(:new).and_return([])

    expect(described_class.present_ids(%w[active-jid missing-jid])).to contain_exactly("active-jid")
  end

  it "fails open when Redis cannot be inspected" do
    allow(Sidekiq::Queue).to receive(:new).and_raise(RedisClient::Error, "redis unavailable")

    expect(described_class.present_ids(%w[jid-1 jid-2])).to contain_exactly("jid-1", "jid-2")
  end
end
