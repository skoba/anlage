import { Controller } from "@hotwired/stimulus"

// 用語サービス（/fhir/r5/ValueSet/$expand）で検索して選ぶ欄（skoba/anlage#369）。
// 選ぶと名称とコードを入れ、名称を書き換えるとコードを外す。名称とコードの組は、保存のときサーバが確かめる。
export default class extends Controller {
  static targets = ["input", "code", "status", "results"]
  static values = { url: String, valueSet: String }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  edit(event) {
    if (event.isComposing) return // 変換中は待つ（確定で compositionend が来る）

    this.codeTarget.value = ""
    this.statusTarget.textContent = ""
    clearTimeout(this.timer)
    this.request?.abort()
    const filter = this.inputTarget.value.trim()
    if (filter === "") return this.close()

    this.timer = setTimeout(() => this.search(filter), 200)
  }

  async search(filter) {
    this.request = new AbortController()
    try {
      const url = `${this.urlValue}?${new URLSearchParams({ url: this.valueSetValue, filter, count: 20 })}`
      const response = await fetch(url, { headers: { Accept: "application/fhir+json" }, signal: this.request.signal })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)

      this.show((await response.json()).expansion.contains || [])
    } catch (error) {
      if (error.name === "AbortError") return

      this.close()
      this.statusTarget.textContent = "検索できませんでした"
    }
  }

  show(entries) {
    this.resultsTarget.replaceChildren(...entries.map((entry) => this.option(entry)))
    this.resultsTarget.hidden = entries.length === 0
    this.statusTarget.textContent = entries.length === 0 ? "候補はありません" : ""
  }

  option(entry) {
    const button = document.createElement("button")
    button.type = "button"
    button.textContent = entry.display
    const code = document.createElement("small")
    const needsModifier = entry.property?.some((p) => p.code === "standaloneForbidden" && p.valueBoolean)
    code.textContent = needsModifier ? `${entry.code}（修飾語と組み合わせる病名）` : entry.code
    button.append(" ", code)
    button.addEventListener("click", () => this.choose(entry))
    const item = document.createElement("li")
    item.append(button)
    return item
  }

  choose(entry) {
    this.inputTarget.value = entry.display
    this.codeTarget.value = entry.code
    this.close()
    this.statusTarget.textContent = `コード ${entry.code}`
    this.inputTarget.focus()
  }

  enterList(event) {
    if (event.key === "Escape") return this.close()
    if (event.key !== "ArrowDown" || event.isComposing || this.resultsTarget.hidden) return

    event.preventDefault()
    this.resultsTarget.querySelector("button")?.focus()
  }

  moveInList(event) {
    if (event.key === "Escape") {
      this.close()
      return this.inputTarget.focus()
    }
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return

    event.preventDefault()
    const buttons = [...this.resultsTarget.querySelectorAll("button")]
    const next = buttons.indexOf(document.activeElement) + (event.key === "ArrowDown" ? 1 : -1)
    if (next < 0) this.inputTarget.focus()
    else buttons[next]?.focus()
  }

  close() {
    clearTimeout(this.timer)
    this.request?.abort()
    this.resultsTarget.hidden = true
    this.resultsTarget.replaceChildren()
  }
}
