class CompositionsController < ApplicationController
  PATIENT_REQUIRED_MESSAGE = "患者を選んでいません。患者を選んでから保存してください".freeze

  def index
    @compositions = Composition.listed.includes(:template).order(created_at: :desc)
    @deleted = Composition.deleted.includes(:template).order(created_at: :desc) # skoba/anlage#374
  end

  def show
    @composition = Composition.find(params[:id])
    # skoba/anlage#191: 帳票の形で読めるか（往復で値が落ちないか）は、修正の判定と同じ。版が最新か・削除済みかは問わない
    @readable = Opt::CompositionEditability.editable?(@composition.template, @composition.rm_composition)
    @values = Opt::CompositionReader.call(@composition.template, JSON.generate(@composition.rm_composition)) if @readable
    @editable = @composition.latest_version? && !@composition.deleted? && @readable
  end

  # 修正の帳票（skoba/anlage#138）。前の版の値を読み戻して入れる。置き換えられた版と、読み戻せない形の記録は 422
  def edit
    @composition = Composition.find(params[:id])
    @template = @composition.template
    return render_not_editable unless editable?(@composition)

    @values = Opt::CompositionReader.call(@template, JSON.generate(@composition.rm_composition))
    @errors = {}
    render "forms/show"
  end

  # 修正の保存。同じ uid で commit し、RM の側に版を 1 つ足す。EHR は元の記録のまま（いまの患者ではない）
  def update
    previous = Composition.find(params[:id])
    @composition = previous
    @template = previous.template
    return render_not_editable unless editable?(previous)

    values = Opt::FormBehaviors.apply(@template, (params[:values] || {}).to_unsafe_h)
    result = Opt::FormValidator.call(@template, values)
    unless result.valid?
      @values = values
      @errors = result.errors
      return render "forms/show", status: :unprocessable_content
    end

    ehr = OpenehrRails::Rm::Composition.latest.find_by(uid: previous.uid)&.ehr
    # 修正の版のイベント時刻は、元の記録の時刻を引き継ぐ（skoba/anlage#171）
    commit = Opt::RmCompositionCommitter.call(@template, values, ehr: ehr, uid: previous.uid,
                                                                recorded_at: Opt::RecordedTime.of(previous.rm_composition))
    composition = @template.compositions.create!(rm_composition: commit.canonical_hash, uid: commit.uid)
    redirect_to form1_return_path(ehr) || composition_path(composition), notice: "修正しました"
  end

  def create
    @template = Template.active.find_by!(template_id: params[:template_id])
    # skoba/anlage#47 変更 4: 帳票の振る舞い（config/form_behaviors.yml）はサーバが権威
    values = Opt::FormBehaviors.apply(@template, (params[:values] || {}).to_unsafe_h)

    # skoba/anlage#36: 閲覧専用テンプレートへの POST は 500 ではなく説明付きの 422
    if @template.preview_only?
      @values = values
      @errors = {}
      return render "forms/show", status: :unprocessable_content
    end

    # skoba/anlage#161（R-20261126-2 の 5）: 記録は必ず EHR に属する。患者を選んでいなければ保存しない
    unless current_ehr
      @values = values
      @errors = { "base" => PATIENT_REQUIRED_MESSAGE }
      return render "forms/show", status: :unprocessable_content
    end

    result = Opt::FormValidator.call(@template, values)
    unless result.valid?
      @values = values
      @errors = result.errors
      return render "forms/show", status: :unprocessable_content
    end

    commit = Opt::RmCompositionCommitter.call(@template, values, ehr: current_ehr)

    composition = @template.compositions.create!(
      rm_composition: commit.canonical_hash,
      uid: commit.uid
    )
    redirect_to form1_return_path(current_ehr) || after_save_path(composition), notice: "保存しました"
  end

  # 削除（skoba/anlage#140）。gem の REST の DELETE（openehr-rails 0.9.0 openehr_api/compositions_controller.rb:57-65）と
  # 同じ論理削除: head を同じ uid・同じ EHR で commit し直して、その版の lifecycle を 523 にする。行は消さない
  def destroy
    @composition = Composition.find(params[:id])
    @template = @composition.template
    head = @composition.rm_head
    unless head && @composition.latest_version? && !@composition.deleted?
      @editable = false
      return render :show, status: :unprocessable_content
    end

    # openehr-rails 0.11.0 の論理削除（版の lifecycle と Contribution を deleted で 1 度に残す。EHR・context/start_time は元のまま）
    OpenehrRails::Rm::CompositionCommitter.delete(uid: head.uid, ehr: head.ehr)
    # skoba/anlage#374: 削除のあとも記録の画面に留まり、削除の版までの履歴を見せる
    redirect_to composition_path(@composition), notice: "削除しました"
  end

  private

  # 1 号用紙から開いた帳票（next=form1。skoba/anlage#365）は、保存した記録の患者の 1 号用紙に戻る。受けるのは決まった値だけ
  def form1_return_path(ehr)
    form1_patient_path(ehr.ehr_id) if ehr && params[:next] == ApplicationHelper::NEXT_FORM1
  end

  # skoba/anlage#294: 定義の組のボタン（via の印）から開いた帳票は、保存のあと、そのボタンの then へ。
  # 試しの表示（下書き）の then の画面は、試しの表示のまま。引けなければ、記録の画面
  def after_save_path(composition)
    target = Definitions::Via.resolve(params[:via], template_id: @template.template_id)
    screen = target&.then&.[]("screen")
    return composition_path(composition) unless screen

    patient_path(current_ehr.ehr_id, screen:, preview: (target.bundle.id if target.bundle.status == "draft"))
  end

  def editable?(composition)
    composition.uid.present? && composition.latest_version? && !composition.deleted? &&
      Opt::CompositionEditability.editable?(composition.template, composition.rm_composition)
  end

  def render_not_editable
    @editable = false
    render :show, status: :unprocessable_content
  end
end
