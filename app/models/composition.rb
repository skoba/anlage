class Composition < ApplicationRecord
  # 権威ストアはCompositionCommitter経由のRMグラフ（openehr_rm_*テーブル）で、
  # AQLはそちらを照会する。このcompositionsテーブルはarchival・原本表示専用であり、
  # AQLの照会対象ではない。
  belongs_to :template

  # 原本は版ごとに 1 行（同じ uid の行が版の数だけ並ぶ。skoba/anlage#138）。各記録の新しい版の行だけ。
  # uid の無い古い行（#9 より前）は、それぞれを 1 つの記録として残す
  scope :latest_versions, -> { where(uid: nil).or(where(id: unscoped.where.not(uid: nil).group(:uid).select("MAX(id)"))) }

  # 削除済み（RM の head の版の lifecycle が 523。skoba/anlage#140）の記録の uid
  def self.deleted_uids
    OpenehrRails::Rm::Composition.latest.joins(:version)
                                 .where(openehr_rm_versions: { lifecycle_state_code: OpenehrRails::Rm::Version::LIFECYCLE_DELETED })
                                 .pluck(:uid)
  end

  # 一覧に出す記録: 各記録の新しい版の行で、削除済みでないもの
  scope :listed, -> { latest_versions.where.not(uid: deleted_uids).or(latest_versions.where(uid: nil)) }

  # 削除済みの記録の、新しい版の行（skoba/anlage#374）
  scope :deleted, -> { latest_versions.where(uid: deleted_uids) }

  def rm_head
    uid && OpenehrRails::Rm::Composition.latest.find_by(uid: uid)
  end

  def deleted?
    rm_head&.version&.lifecycle_state_code == OpenehrRails::Rm::Version::LIFECYCLE_DELETED
  end

  # 同じ記録の版の行（古い順）。版の番号は、この並びの 1 から（commit 1 回につき行 1 つ）
  def versions
    uid ? self.class.where(uid: uid).order(:id) : self.class.where(id: id)
  end

  # 削除の日時（RM の削除の版の Contribution）。削除済みでなければ nil。原本の行は、削除では増えない
  def deleted_at
    rm_head.version.contribution.time_committed if deleted?
  end

  # 版ごとの変更者の氏名（skoba/anlage#376 の段 3）。RM の版の順（作成、修正…、あれば削除）。
  # だれが書いたか分からない版（ログインなしで保存した版）は nil
  def committer_names
    return [] unless uid

    OpenehrRails::Rm::Version.of_object(uid).order(:id).includes(:contribution).map do |version|
      name = version.contribution&.committer_name
      name unless name == OpenehrRails.default_composer_name
    end
  end

  def latest_version?
    versions.last == self
  end

  def concept
    rm_composition["name"]&.dig("value") || template.template_id
  end
end
