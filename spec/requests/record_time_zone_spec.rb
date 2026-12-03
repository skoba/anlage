require "rails_helper"

# 記録の時刻を、配備先の時刻帯つきで書く（skoba/anlage#346。計画 docs/design/record-time-zone-plan.md、R-20261129-1）。
# 時刻帯は設定 ANLAGE_TIME_ZONE（既定は Asia/Tokyo）で、config.time_zone に入る。
RSpec.describe "記録の時刻の時刻帯", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { select_patient }

  let!(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/CardiologyEncounter.opt").read).tap(&:save!) }

  def save_record(at:)
    travel_to(Time.iso8601(at)) do
      post "/compositions/#{template.template_id}", params: { values: { "blood_pressure_at0004" => "148", "blood_pressure_at0005" => "86" } }
    end
    expect(response).to have_http_status(:redirect)
    Composition.order(:id).last
  end

  it "既定の時刻帯は Asia/Tokyo" do
    expect(Time.zone.name).to eq("Asia/Tokyo")
  end

  it "帳票から保存した記録の、イベントの時刻と履歴の起点が、時刻帯のオフセットつきで書かれる" do
    observation = save_record(at: "2026-11-25T03:00:00Z").rm_composition.dig("content", 0)

    expect(observation.dig("data", "events", 0, "time", "value")).to eq("2026-11-25T12:00:00+09:00")
    expect(observation.dig("data", "origin", "value")).to eq("2026-11-25T12:00:00+09:00")
  end

  def context_start_time(composition)
    OpenehrRails::Rm::Composition.latest.find_by!(uid: composition.uid).to_canonical_hash.dig("context", "start_time", "value")
  end

  # 時点だけを渡すと、読むときの時刻帯で文字が変わる。書いた文字で渡すと、設定を変えたあとも、書いたまま残る
  it "context の start_time は、書いた文字（オフセットつき）のまま残る。時刻帯の設定を変えても変わらない" do
    composition = save_record(at: "2026-11-25T03:00:00Z")

    expect(Time.use_zone("UTC") { context_start_time(composition) }).to eq("2026-11-25T12:00:00+09:00")
  end

  it "修正の版は、元の記録の context の start_time の、書いた文字を引き継ぐ" do
    composition = save_record(at: "2026-11-25T03:00:00Z")

    Time.use_zone("UTC") do
      travel_to(Time.iso8601("2026-11-26T03:00:00Z")) do
        patch "/compositions/#{composition.id}", params: { values: { "blood_pressure_at0004" => "146", "blood_pressure_at0005" => "86" } }
      end
    end
    expect(response).to have_http_status(:redirect)

    expect(Time.use_zone("UTC") { context_start_time(composition) }).to eq("2026-11-25T12:00:00+09:00")
  end

  # 動いている時刻帯を、利用者が画面で確かめられる（R-20261129-1。文言は docs/demo/ui-vocabulary.md の「患者」の行）
  it "患者の画面に、動いている時刻帯が出る" do
    get "/patients/#{spec_patient.ehr_id}"

    expect(Nokogiri::HTML(response.body).at_css("#time_zone").text.squish).to eq("日付の時刻帯: Asia/Tokyo")
  end
end
