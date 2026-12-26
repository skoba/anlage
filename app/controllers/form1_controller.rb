# 1 号用紙の中段（傷病名欄）と、病名登録の入口（skoba/anlage#365、docs/design/form1-disease-list-plan.md）
class Form1Controller < ApplicationController
  before_action { @patient = OpenehrRails::Rm::Ehr.find_by!(ehr_id: params[:id]) }

  def show
    @diseases = Charts::Form1.call(@patient)
    @deleted = Charts::Form1.call(@patient, deleted: true) # skoba/anlage#374
    @templates = Charts::Form1.registration_templates
    @originals = Composition.latest_versions.where(uid: (@diseases + @deleted).map { _1.record.uid }).index_by(&:uid)
  end

  # この患者を選んでから、病名登録の帳票へ進む（別の患者の EHR に保存しないため）
  def register
    template = Charts::Form1.registration_templates.find { _1.template_id == params[:template_id] }
    raise ActiveRecord::RecordNotFound, "no registration template" unless template

    session[:ehr_id] = @patient.ehr_id
    redirect_to form_path(template.template_id, next: ApplicationHelper::NEXT_FORM1)
  end
end
