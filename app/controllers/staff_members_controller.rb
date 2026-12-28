# 職員の一覧と、役割を付ける画面（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節の 5）。
# 管理だけが使う（Auth::Policy）。OIDC の設定が無いときは 404
class StaffMembersController < ApplicationController
  before_action { head :not_found unless Auth.config.enabled? }

  def index
    @staff_members = StaffMember.order(:display_name, :id)
  end

  def update
    staff = StaffMember.find(params[:id])
    staff.assign_attributes(staff_params)
    if staff.valid? && StaffMember.leaves_an_admin?(staff)
      staff.save!
      redirect_to staff_members_path, notice: "職員を更新しました。"
    else
      @error = staff.valid? ? "有効な管理が 1 人もいなくなります。先に、ほかの職員を管理にしてください。" : "役割が正しくありません。"
      @staff_members = StaffMember.order(:display_name, :id)
      render :index, status: :unprocessable_content
    end
  end

  private

  def staff_params
    attributes = params.expect(staff_member: %i[role active])
    attributes[:role] = attributes[:role].presence if attributes.key?(:role)
    attributes
  end
end
