# 簡易の用語サービスのマスターを入れる（docs/design/terminology-service-plan.md 4 節、skoba/anlage#322）。
# マスターのファイルは、運用者が診療報酬情報提供サービスから取る（リポジトリには置かない）
namespace :terminology do
  desc "Load a receipt master (KIND=disease|modifier VERSION=yyyy-mm-dd FILE=path [RETIRED=path to the old disease-name file]). Replaces the loaded version of that kind"
  task load: :environment do
    kind, version, file = ENV.values_at("KIND", "VERSION", "FILE")
    if [ kind, version, file ].any?(&:blank?)
      abort "使い方: bin/rails terminology:load KIND=disease|modifier VERSION=<配布の日付 yyyy-mm-dd> FILE=<マスターのファイル> [RETIRED=<旧傷病名管理ファイル>]"
    end

    code_system = Terminology::Loader.call(kind: kind, version: version, path: file, retired_path: ENV["RETIRED"].presence)
    concepts = code_system.concepts
    puts "#{kind} の版 #{version} を入れた: #{concepts.count} 件（廃止 #{concepts.where(status: 'retired').count} 件）"
    Template.refresh_lookup_inputs!.each { |template, name, kind| puts "#{template.template_id} v#{template.version}: #{name} の入力を #{kind} にした" }
  rescue Terminology::Loader::FormatError => e
    abort "入れなかった: #{e.message}"
  end
end
