require "rails_helper"

RSpec.describe "Composition preview units", type: :request do
  let(:template) do
    Template.build_from_opt_xml(
      Rails.root.join("spec/fixtures/opt/LabResultReport.opt").read
    ).tap(&:save!)
  end

  it "fills in a free-text unit from the imported Composition" do
    values = {
      "laboratory_test_result_at0005" => "血液検査",
      "laboratory_test_analyte_at0024" => "空腹時血糖",
      "laboratory_test_analyte_at0001" => "98",
      "laboratory_test_analyte_at0001__units" => "mg/dL"
    }
    composition = Opt::CompositionBuilder.new(template, values).build
    json = OpenEHR::Serializer::RMJSONSerializer.new(composition).serialize
    file = Tempfile.new([ "composition", ".json" ])
    file.write(json)
    file.flush

    post templates_preview_path, params: {
      file: Rack::Test::UploadedFile.new(
        file.path, "application/json", false, original_filename: "composition.json"
      )
    }

    expect(response).to have_http_status(:ok)
    unit_input = Nokogiri::HTML(response.body).at_css(
      "#field_laboratory_test_analyte_at0001__units"
    )
    expect(unit_input).not_to be_nil
    expect(unit_input["value"]).to eq("mg/dL")
  end
end
