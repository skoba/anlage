require "rails_helper"

# 検索のために文字をそろえる（skoba/anlage#322、計画書 6 節）。名称とコードそのものは書き換えない（そろえた文字は別の列）
RSpec.describe Terminology::Normalizer do
  it "ひらがなをカタカナにする" do
    expect(described_class.call("とうにょうびょう")).to eq("トウニョウビョウ")
  end

  it "全角の英数を半角に、半角のカナを全角にする" do
    expect(described_class.call("２型ﾄｳﾆｮｳﾋﾞｮｳ")).to eq("2型トウニョウビョウ")
  end

  it "英字の大小をそろえる" do
    expect(described_class.call("ＡーＰｗｉｎｄｏｗ")).to eq("aーpwindow")
  end
end
