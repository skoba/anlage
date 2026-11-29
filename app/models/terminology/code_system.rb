module Terminology
  # いま入っているマスターの版（種類ごとに 1 行）。source_files は、取り込んだファイルの名前・SHA-256・行数
  class CodeSystem < ApplicationRecord
    KINDS = %w[disease modifier].freeze

    has_many :concepts, class_name: "Terminology::Concept", dependent: :delete_all
    validates :kind, inclusion: { in: KINDS }, uniqueness: true
    validates :version, presence: true
  end
end
