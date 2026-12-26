module Records
  # AQL の結果の各行が、どの記録（COMPOSITION）から来たか（skoba/anlage#380）。問い合わせが uid を選んでいなくても引く。
  # gem の結果（ResultSet）は選んだ列しか持たないので、読み込んだ問い合わせの列の後ろに、FROM の COMPOSITION の uid を足して、もう一度引く。
  # 集約の行（COUNT など）と、FROM に COMPOSITION の無い問い合わせには、対応が無い
  class AqlSources
    Model = OpenEHR::AQL::Model
    # result: 元の問い合わせと同じ行（ResultSet）、records: 行ごとの uid の配列
    Result = Data.define(:result, :records)

    def self.call(aql, params: {}) = new(aql, params).call

    def initialize(aql, params)
      @query = OpenehrRails::Aql::QueryValidator.validate!(aql)
      @params = params
      @variables = []
    end

    def call
      containment = name_compositions(@query.from_clause.containment)
      return Result.new(result: OpenEHR::AQL::ResultSet.new(columns: [], rows: []), records: []) if aggregate? || @variables.empty?

      pairs = execute(containment).rows.map { |row| [ row.first(columns.size), row.drop(columns.size).compact.uniq ] }
      pairs = merge_distinct(pairs) if distinct?
      Result.new(result: OpenEHR::AQL::ResultSet.new(columns: columns.map { _1.alias_name.to_s }, rows: pairs.map(&:first)), records: pairs.map(&:last))
    end

    private

    def columns = @query.select_clause.columns
    def distinct? = @query.select_clause.distinct
    def aggregate? = columns.any? { _1.expression.is_a?(Model::AggregateFunctionCall) }

    # DISTINCT は、uid の列を足すと行がまとまらない。外して引き、選んだ列でまとめてから、件数の制限を掛ける
    def execute(containment)
      select = Model::SelectClause.new(columns: columns + uid_columns, top: (@query.select_clause.top unless distinct?))
      query = Model::Query.new(select_clause: select, from_clause: Model::FromClause.new(containment:), where_clause: @query.where_clause,
                               order_by_clause: @query.order_by_clause, limit_clause: (@query.limit_clause unless distinct?))
      query.execute(OpenehrRails::Aql::DatasetAdapter.build, params: @params)
    end

    def merge_distinct(pairs)
      merged = pairs.group_by(&:first).map { |row, group| [ row, group.flat_map(&:last).uniq ] }
      top = @query.select_clause.top
      merged = top.direction == :backward ? merged.last(top.count) : merged.first(top.count) if top
      limit = @query.limit_clause
      limit ? merged.drop(limit.offset).first(limit.limit) : merged
    end

    def uid_columns
      path = Model::ObjectPath.new(segments: %w[uid value].map { Model::PathPart.new(attribute: _1) })
      @variables.uniq.map { |variable| Model::SelectColumn.new(expression: Model::IdentifiedPath.new(variable:, path:)) }
    end

    # FROM の COMPOSITION の変数を集める。変数の無いものには名前を付ける。NOT CONTAINS の中は、行に出ない
    def name_compositions(node)
      case node
      when Model::Containment
        Model::Containment.new(parent: name_compositions(node.parent), negated: node.negated,
                               child: node.negated ? node.child : name_compositions(node.child))
      when Model::ContainmentAnd, Model::ContainmentOr
        node.class.new(left: name_compositions(node.left), right: name_compositions(node.right))
      when Model::ClassExpression
        node.class_name.upcase == "COMPOSITION" ? named(node) : node
      else node
      end
    end

    def named(node)
      @variables << (node.variable || "__record_#{@variables.size}")
      Model::ClassExpression.new(class_name: node.class_name, variable: @variables.last, predicate: node.predicate)
    end
  end
end
