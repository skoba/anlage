module Auth
  # 入口の確かめ（skoba/anlage#376、docs/design/oidc-login-plan.md 4・6 節）。anlage の controller の before_action と、
  # engine の OpenehrRails.authenticate_with の hook の両方から、controller を渡して呼ぶ。設定が無ければ何もしない。
  module Gate
    LOGIN_PATH = "/login".freeze
    STAFF_KEY = :staff_uid
    SEEN_KEY = :staff_seen_at

    module_function

    def enforce(controller)
      return unless Auth.config.enabled?

      staff = current_staff(controller)
      return deny_login(controller) unless staff

      controller.session[SEEN_KEY] = Time.current.to_i
      required = Policy.required_role(controller_path: controller.controller_path, action: controller.action_name,
                                      request_method: controller.request.request_method)
      forbid(controller) unless Policy.allows?(staff.role, required)
    end

    # ログイン中の職員。時間切れ、無効にした職員、ログインしていないときは nil（時間切れはセッションを消す）
    def current_staff(controller)
      return nil unless Auth.config.enabled?

      session = controller.session
      uid = session[STAFF_KEY]
      return nil if uid.blank?

      if session[SEEN_KEY].to_i < Auth.config.session_timeout.ago.to_i
        controller.reset_session
        return nil
      end
      StaffMember.active.find_by(uid: uid)
    end

    def sign_in(controller, staff)
      controller.reset_session # セッションの固定化を防ぐ
      controller.session[STAFF_KEY] = staff.uid
      controller.session[SEEN_KEY] = Time.current.to_i
    end

    def deny_login(controller)
      if controller.request.format.html?
        controller.redirect_to LOGIN_PATH
      else
        controller.head :unauthorized
      end
    end

    def forbid(controller)
      if controller.request.format.html?
        controller.render template: "sessions/forbidden", layout: false, status: :forbidden
      else
        controller.head :forbidden
      end
    end
  end
end
