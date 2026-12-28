module Auth
  # 役割と操作の対応（skoba/anlage#376、docs/design/oidc-login-plan.md 4 節）。
  # 役割は 3 つで、管理は記録を、記録は閲覧を兼ねる。anlage の controller と engine の controller に、同じ表を使う。
  module Policy
    ROLES = %w[viewer recorder admin].freeze
    ROLE_NAMES = { "viewer" => "閲覧", "recorder" => "記録", "admin" => "管理" }.freeze

    # 管理だけの controller と、管理だけの操作
    ADMIN_CONTROLLERS = %w[staff_members].freeze
    ADMIN_ACTIONS = %w[templates#create templates#preview].freeze
    # engine のテンプレートの管理画面は、読むのは閲覧、書くのは管理
    ADMIN_WRITE_CONTROLLERS = %w[openehr_rails/templates].freeze
    # GET でなくても、読むだけの操作（問い合わせが長いので POST）と、セッションの中だけの操作（患者の選択）
    READ_ACTIONS = %w[
      aql_records#create queries#ask openehr_rails/queries#execute
      patients#select patients#deselect form1#register
    ].freeze

    module_function

    def required_role(controller_path:, action:, request_method:)
      key = "#{controller_path}##{action}"
      read = %w[GET HEAD].include?(request_method.to_s.upcase) || READ_ACTIONS.include?(key)
      return "admin" if ADMIN_CONTROLLERS.include?(controller_path) || ADMIN_ACTIONS.include?(key)
      return "admin" if !read && ADMIN_WRITE_CONTROLLERS.include?(controller_path)

      read ? "viewer" : "recorder"
    end

    def allows?(role, required)
      ROLES.include?(role) && ROLES.index(role) >= ROLES.index(required)
    end
  end
end
