# OIDC のログインとログアウト（skoba/anlage#376、docs/design/oidc-login-plan.md 6 節）。
# 設定が無いときは、どの操作も 404（ログインの無い、いまの動きのまま）
class SessionsController < ApplicationController
  skip_before_action :enforce_access
  before_action { head :not_found unless Auth.config.enabled? }

  # GET /login。ログインの開始は POST だけ（CSRF の対策）なので、ボタンを出す
  def new
    render layout: false
  end

  # GET /auth/openid_connect/callback。ID 基盤から戻ったところ
  def create
    auth = request.env["omniauth.auth"]
    return redirect_to(login_path, alert: "ログインできませんでした。") unless auth&.uid.present?

    staff = StaffMember.sign_in!(issuer: Auth.config.issuer, subject: auth.uid,
                                 name: auth.info&.name.presence || auth.info&.nickname,
                                 admin_subjects: Auth.config.admin_subjects)
    return redirect_to(login_path, alert: "この職員は無効になっています。管理者に確かめてください。") unless staff.active?

    Auth::Gate.sign_in(self, staff)
    redirect_to root_path
  end

  # GET /auth/failure。ID 基盤が失敗を返したとき（OmniAuth がここへ送る）
  def failure
    redirect_to login_path, alert: "ログインできませんでした。"
  end

  # DELETE /logout
  def destroy
    reset_session
    redirect_to login_path, notice: "ログアウトしました。"
  end
end
