class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # OIDC の設定があるときだけ、ログインと役割を確かめる（skoba/anlage#376）。無ければ何もしない
  before_action :enforce_access
  # ログイン中の職員を、この要求で commit する版の変更者にする（skoba/anlage#376 の段 3）。Rails が要求ごとに消す
  before_action { OpenehrRails::Current.committer = current_staff&.party }

  helper_method :current_ehr, :current_staff

  private

  def enforce_access
    Auth::Gate.enforce(self)
  end

  # ログイン中の職員（skoba/anlage#376）。OIDC の設定が無いとき、ログインしていないときは nil
  def current_staff
    return @current_staff if defined?(@current_staff)

    @current_staff = Auth::Gate.current_staff(self)
  end

  # いまの患者の EHR（skoba/anlage#134・#136）。選んでいないか、EHR が無くなっていれば nil
  def current_ehr
    return @current_ehr if defined?(@current_ehr)

    @current_ehr = session[:ehr_id] && OpenehrRails::Rm::Ehr.find_by(ehr_id: session[:ehr_id])
  end
end
