# 職員（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節）。記録に書くのは uid（UUID）と当時の氏名で、
# ID 基盤の発行者（issuer）と利用者番号（subject）は、この表の中だけに置く。パスワードは持たない
class StaffMember < ApplicationRecord
  validates :uid, presence: true, uniqueness: true
  validates :display_name, presence: true
  validates :issuer, presence: true
  validates :subject, presence: true, uniqueness: { scope: :issuer }
  validates :role, inclusion: { in: Auth::Policy::ROLES }, allow_nil: true

  before_validation { self.uid ||= SecureRandom.uuid }

  # 記録に残す職員の ID（uid）の出どころ。openEHR の PARTY_REF.namespace
  PARTY_NAMESPACE = "anlage-staff".freeze

  scope :active, -> { where(active: true) }

  # ID 基盤から戻ったときに呼ぶ。はじめての人は役割なしで作る（admin_subjects に名指しされた人だけ、管理）。
  # 2 度目からは同じ行で、氏名をいまのものに直す。役割は変えない
  def self.sign_in!(issuer:, subject:, name:, admin_subjects: [])
    staff = find_or_initialize_by(issuer: issuer, subject: subject)
    staff.role = "admin" if staff.new_record? && admin_subjects.include?(subject)
    staff.update!(display_name: name.presence || subject, last_signed_in_at: Time.current)
    staff
  end

  # staff の変更（未保存）を保存しても、有効な管理が 1 人は残るか
  def self.leaves_an_admin?(staff)
    return true if staff.active? && staff.role == "admin"

    active.where(role: "admin").where.not(id: staff.id).exists?
  end

  # 記録に残す形（skoba/anlage#376 の段 3）。氏名はそのときのもの、ID は変わらない uid
  def party
    OpenehrRails::Rm::Party.new(name: display_name, id: uid, namespace: PARTY_NAMESPACE)
  end

  def role_name
    Auth::Policy::ROLE_NAMES.fetch(role, "役割なし")
  end
end
