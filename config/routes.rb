Rails.application.routes.draw do
  mount OpenehrRails::Engine => "/openehr"
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # 患者（EHR）の一覧・作成・詳細（skoba/anlage#130、docs/design/m3-plan.md 7 節）。:id は ehr_id
  # いまの患者の選択と解除（skoba/anlage#134）。選んだ患者はセッションに持つ
  delete "patients/selection", to: "patients#deselect", as: :patient_selection
  resources :patients, only: %i[index create show] do
    post :select, on: :member
    # 1 号用紙の中段（傷病名欄）と、病名登録の入口（skoba/anlage#365、docs/design/form1-disease-list-plan.md）
    get "form1", to: "form1#show", as: :form1, on: :member
    post "form1/register", to: "form1#register", as: :form1_register, on: :member
    # テンプレートが未登録の記録の閲覧（skoba/anlage#182、docs/design/m3-plan.md 8.3）。:uid は RM の composition の uid
    get "records/:uid", to: "patients#record", as: :record, on: :member, format: false, constraints: { uid: /[^\/]+/ }
  end

  # ID（記録の uid か EHR ID）から、その画面へ移る（skoba/anlage#378。AQL 照会の結果のリンク）
  get "records/:uid", to: "records#show", as: :record_lookup, format: false, constraints: { uid: /[^\/]+/ }

  # AQL 照会の結果の行と記録の対応（skoba/anlage#380。照会の画面だけが使う。読むだけだが、問い合わせが長いので POST）
  post "aql/records", to: "aql_records#create", as: :aql_records, format: false

  # 定義の組の画面（読むだけ。skoba/anlage#296、docs/design/definition-registration-plan.md 4 節）。
  # 登録・動かす・戻すは rake だけ（画面から書き込む route を作らない。認証が無いため）
  get "definitions",     to: "definitions#index", as: :definitions
  get "definitions/:id", to: "definitions#show",  as: :definition, constraints: { id: /\d+/ }

  get  "templates",         to: "templates#index"
  post "templates/preview", to: "templates#preview"
  post "templates",         to: "templates#create"
  # テンプレートの詳細と版の履歴（skoba/anlage#98、docs/design/m3-plan.md 3 節）
  get  "templates/:template_id", to: "templates#show", as: :template,
       format: false, constraints: { template_id: /[^\/]+/ }
  # 2 つの版の差分（skoba/anlage#100）。?from=<版>&to=<版>
  get  "templates/:template_id/diff", to: "templates#diff", as: :template_diff,
       format: false, constraints: { template_id: /[^\/]+/ }
  get  "templates/:template_id/versions/:version", to: "templates#show", as: :template_version,
       format: false, constraints: { template_id: /[^\/]+/, version: /[^\/]+/ }

  get "pathcards/search", to: "pathcards#search"
  # クエリビルダー（docs/design/s2-query-builder-plan.md 6.4）。状態は URL のパラメータだけ
  get "queries/new", to: "queries#new", as: :new_query
  # 文で問う（docs/design/s4-nl-aql-plan.md 7 節の段 3）。LLM を呼ぶので POST。うまくいけば、選択を入れた queries/new に移る
  post "queries/ask", to: "queries#ask", as: :ask_query

  get  "forms/:template_id",        to: "forms#show", as: :form,
       format: false, constraints: { template_id: /[^\/]+/ }
  post "compositions/:template_id", to: "compositions#create", as: :template_compositions,
       format: false, constraints: { template_id: /[^\/]+/ }
  get  "compositions",              to: "compositions#index"
  get  "compositions/:id",          to: "compositions#show", as: :composition
  # カルテ記録の修正（新しい版。skoba/anlage#138）
  get   "compositions/:id/edit",    to: "compositions#edit", as: :edit_composition
  patch "compositions/:id",         to: "compositions#update"
  # カルテ記録の削除（論理削除。skoba/anlage#140）
  delete "compositions/:id",        to: "compositions#destroy"

  get "fhir/r5/StructureDefinition/:id", to: "fhir/profiles#show",
      constraints: { id: /[^\/]+/ }, format: false

  # 用語サービスの FHIR の操作（読むだけ。skoba/anlage#324、R-20261129-10 の G6）
  get "fhir/r5/CodeSystem/$lookup", to: "fhir/terminology#lookup", format: false
  get "fhir/r5/ValueSet/$expand", to: "fhir/terminology#expand", format: false
  get "fhir/r5/ValueSet/$validate-code", to: "fhir/terminology#validate_code", format: false

  # OIDC のログインとログアウト（skoba/anlage#376、docs/design/oidc-login-plan.md 6 節）。設定が無いときは 404。
  # ログインの開始（POST /auth/openid_connect）は、OmniAuth の列（OptionalOidc）が受ける
  get    "login",  to: "sessions#new",     as: :login
  delete "logout", to: "sessions#destroy", as: :logout
  get    "auth/failure",            to: "sessions#failure"
  get    "auth/:provider/callback", to: "sessions#create"
  # 職員の一覧と、役割を付ける画面（管理だけ）
  resources :staff_members, only: %i[index update]

  root "templates#index"
end
