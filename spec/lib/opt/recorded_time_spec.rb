require "rails_helper"

# 患者の画面の列に使う、記録した時刻（最初の OBSERVATION の最初の EVENT の time）の読み方（skoba/anlage#346、R-20261129-1）。
# 分かっているところまでを表し、補わない: 月まで・年までの値は、書かれた値のままの列。位置（並べ替えとグラフ）は、いちばん早い時点。
# 時刻帯の無い値と、日までの値は、設定した時刻帯（Time.zone）で読む。
RSpec.describe Opt::RecordedTime, ".column" do
  def canonical(time)
    { "content" => [ { "_type" => "OBSERVATION", "data" => { "events" => [ { "time" => { "value" => time } } ] } } ] }
  end

  def column(time) = described_class.column(canonical(time))

  it "年までの値は、書かれた値の列。位置はその年のはじめ" do
    expect(column("2026")).to have_attributes(at: Time.zone.local(2026, 1, 1), label: "2026")
  end

  it "月までの値は、書かれた値の列（1 日に寄せない）。位置はその月のはじめ" do
    expect(column("2026-03")).to have_attributes(at: Time.zone.local(2026, 3, 1), label: "2026-03")
  end

  it "日までの値は、その日の列。位置は、設定した時刻帯のその日の 0 時" do
    expect(column("2026-03-01")).to have_attributes(at: Time.zone.local(2026, 3, 1), label: "2026-03-01")
  end

  it "時刻帯の無い値は、設定した時刻帯の時刻として読む" do
    expect(column("2026-03-01T09:30:00")).to have_attributes(at: Time.zone.local(2026, 3, 1, 9, 30), label: "2026-03-01")
    expect(column("2026-03-01T09:30")).to have_attributes(at: Time.zone.local(2026, 3, 1, 9, 30), label: "2026-03-01")
  end

  it "時刻帯のある値は、その時点。列は、設定した時刻帯の日付" do
    expect(column("2026-02-28T16:00:00Z")).to have_attributes(at: Time.utc(2026, 2, 28, 16), label: "2026-03-01")
    expect(Time.use_zone("UTC") { column("2026-02-28T16:00:00Z") }).to have_attributes(label: "2026-02-28")
  end

  it "読めない値と、OBSERVATION の無い記録は nil" do
    expect(column("2026-03-01T09")).to be_nil
    expect(described_class.column({ "content" => [] })).to be_nil
  end
end
