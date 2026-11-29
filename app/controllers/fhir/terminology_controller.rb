module Fhir
  # FHIR R5 の用語の操作の形（$lookup・$expand・$validate-code）。計画書 docs/design/terminology-service-plan.md 3.2 節、
  # skoba/anlage#324、R-20261129-10 の G6。用語サービスの口（Terminology.lookup・expand・validate_code）だけを呼ぶ。読むだけ
  class TerminologyController < ApplicationController
    FHIR_CONTENT_TYPE = "application/fhir+json"
    STANDALONE_FORBIDDEN = "standaloneForbidden"

    def lookup
      return required("system と code") if params[:system].blank? || params[:code].blank?

      found = Terminology.lookup(system: params[:system], code: params[:code])
      case found.outcome
      when :not_supported then outcome(:bad_request, "not-supported", "この体系は lookup で扱わない: #{params[:system]}")
      when :not_loaded then outcome(:not_found, "not-found", "この体系のマスターが入っていない: #{params[:system]}")
      when :not_found then outcome(:not_found, "not-found", "コード #{params[:code]} は #{params[:system]} に無い")
      else render_fhir(lookup_parameters(found))
      end
    end

    def expand
      return required("url") if params[:url].blank?

      expansion = Terminology.expand(value_set: params[:url], filter: params[:filter], count: params[:count].presence || Terminology::Operations::DEFAULT_COUNT)
      return outcome(:bad_request, "not-supported", "この値集合は expand で扱わない: #{params[:url]}") if expansion.outcome == :not_supported

      render_fhir(value_set(expansion))
    end

    def validate_code
      return required("url、system と code") if [ params[:url], params[:system], params[:code] ].any?(&:blank?)

      validation = Terminology.validate_code(value_set: params[:url], system: params[:system], code: params[:code], display: params[:display])
      parameters = [ { name: "result", valueBoolean: validation.result } ]
      parameters << { name: "message", valueString: validation.message } if validation.message
      parameters << { name: "display", valueString: validation.display } if validation.display
      render_fhir({ resourceType: "Parameters", parameter: parameters })
    end

    private

    def lookup_parameters(found)
      parameters = [
        { name: "version", valueString: found.version },
        { name: "display", valueString: found.display },
        { name: "designation", part: [ { name: "language", valueCode: "ja" }, { name: "value", valueString: found.kana } ] },
        property("status", valueCode: found.status)
      ]
      found.codings.each do |coding|
        code = coding[:role] || "coding"
        extra = coding[:basis] ? [ { name: "basis", valueCode: coding[:basis] } ] : []
        parameters << property(code, { valueCoding: coding.slice(:system, :code) }, extra)
      end
      parameters << property("successor", valueCoding: found.successor) if found.successor
      parameters << property("modifierPosition", valueCode: found.modifier_position) if found.modifier_position
      { resourceType: "Parameters", parameter: parameters }
    end

    def property(code, value, extra = [])
      { name: "property", part: [ { name: "code", valueCode: code }, { name: "value", **value }, *extra ] }
    end

    def value_set(expansion)
      contains = expansion.contains.map do |entry|
        entry.slice(:system, :code, :display).merge(property: [ { code: STANDALONE_FORBIDDEN, valueBoolean: entry[:standalone_forbidden] } ])
      end
      expansion_parameters = [ ({ name: "filter", valueString: params[:filter] } if params[:filter]), { name: "count", valueInteger: count } ].compact
      {
        resourceType: "ValueSet", url: params[:url], status: "active",
        expansion: { timestamp: Time.current.iso8601, parameter: expansion_parameters, property: [ { code: STANDALONE_FORBIDDEN } ], contains: contains }
      }
    end

    def count = (params[:count].presence || Terminology::Operations::DEFAULT_COUNT).to_i.clamp(1, Terminology::Operations::MAX_COUNT)

    def required(what) = outcome(:bad_request, "required", "#{what} が要る")

    def outcome(status, code, diagnostics)
      render_fhir({ resourceType: "OperationOutcome", issue: [ { severity: "error", code: code, diagnostics: diagnostics } ] }, status: status)
    end

    def render_fhir(resource, status: :ok)
      render json: resource, status: status, content_type: FHIR_CONTENT_TYPE
    end
  end
end
