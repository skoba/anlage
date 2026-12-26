# AQL 照会の結果の行と記録の対応（skoba/anlage#380）。AQL 照会の画面だけが使う。
# 問い合わせを実行するので、engine の画面と同じ入り方の判定（authenticate_openehr_access!）を受ける
class AqlRecordsController < OpenehrRails::ApplicationController
  rescue_from OpenehrRails::Aql::Error, OpenEHR::AQL::Error do |error|
    render json: { error: error.message }, status: :unprocessable_content
  end

  def create
    body = request.request_parameters
    sources = Records::AqlSources.call(body["q"].to_s, params: body["query_parameters"].to_h)
    # 行は、照会の画面に出ているものと同じかを、画面の側で確かめるために返す
    render json: { rows: JSON.parse(sources.result.to_json)["rows"], records: sources.records }
  end
end
