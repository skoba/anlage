# ID から画面を開く（skoba/anlage#378）。AQL 照会の結果の、記録の uid と EHR ID のリンクの行き先
class RecordsController < ApplicationController
  def show
    # 版つきの uid（uid::system_id::version）でも、最新の版へ
    uid = params[:uid].split("::").first
    if (original = Composition.latest_versions.find_by(uid:))
      redirect_to composition_path(original)
    elsif (record = OpenehrRails::Rm::Composition.latest.not_deleted.find_by(uid:)) && record.ehr
      redirect_to record_patient_path(record.ehr.ehr_id, uid:)
    else
      redirect_to patient_path(OpenehrRails::Rm::Ehr.find_by!(ehr_id: uid).ehr_id)
    end
  end
end
