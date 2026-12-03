require "rails_helper"

# 患者の画面の記録日は、設定した時刻帯（Time.zone）の日付で出す（skoba/anlage#346。時刻帯を 1 か所に寄せる）。
RSpec.describe PatientsHelper, type: :helper do
  describe "#recorded_date" do
    let(:time) { Time.iso8601("2026-01-14T20:00:00Z") }

    it "既定の時刻帯（Asia/Tokyo）では、日本の日付" do
      expect(helper.recorded_date(time)).to eq("2026-01-15")
    end

    it "時刻帯を変えると、その時刻帯の日付" do
      expect(Time.use_zone("UTC") { helper.recorded_date(time) }).to eq("2026-01-14")
    end

    it "時刻が無ければ —" do
      expect(helper.recorded_date(nil)).to eq("—")
    end
  end
end
