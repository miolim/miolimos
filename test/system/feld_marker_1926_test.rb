require "application_system_test_case"

# #1926 (aus immoOS #1818; Hans dort: „Auswahlfelder … haben keine Marker. Wenn
# ich sie im Beschriftungsmodus anklicke, kommt lediglich ‚Hauptfenster >
# Karte'"): Jedes Eingabefeld soll sich benennen lassen — über seinen Schlüssel,
# seine Beschriftung, die gewählte Option oder den Platzhalter
# (lib/hilfe_marker_fuer#feldText).
#
# Der Wächter unten prüft das auf unseren eigenen Cards (Aufgabe,
# Wissenseintrag, Rechnung) — im Fork stehen dort Immobilien-Cards, die es bei
# uns nicht gibt. Er meldet künftig jedes Feld, das ohne Namen bleibt.
class FeldMarker1926Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Invoice Topic Actor Source].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @task = Task.create!(title: "Markenprobe", creator: @hans, status: "open")
    @item = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Markennotiz", item_type: "note",
                                  creator: @hans, file_path: "x/markennotiz.md", content_hash: "h", body: "")
    # Ausgehend + Entwurf: nur so zeigt die Card das Status-Auswahlfeld (#946).
    @invoice = Invoice.create!(kind: :rechnung, status: :entwurf, creator: @hans,
                               document_date: Date.new(2026, 10, 1))
  end

  def tooltip = page.evaluate_script("document.querySelector('div.fixed.pointer-events-none.bg-slate-900')?.textContent ?? null")

  def modus_an
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: '.', ctrlKey: true, bubbles: true }))")
    assert_selector "html[data-ui-inspect='on']", wait: 5
  end

  def tooltip_wird(muster, frist: 10)
    ende = Time.current + frist
    sleep 0.1 until tooltip.to_s.match?(muster) || Time.current > ende
    tooltip
  end

  # Das Suchfeld trägt seinen Schlüssel selbst (shared/_list_search) — der
  # Marker steht ohne Rückfrage fest.
  test "#1926: ein Suchfeld nennt sich über seinen eigenen Schlüssel" do
    visit "/dashboard?stack=list:tasks"
    feld = find("[data-uuid='list:tasks'] input[data-i18n-key]", wait: 15, match: :first)
    modus_an
    feld.hover
    assert_equal ":feld:tasks.list_search_placeholder:", tooltip_wird(/tasks\./)
  end

  # Der Wächter: Für jedes sichtbare Eingabefeld dieser Cards muss der Modus
  # einen Marker finden — Schlüssel direkt oder per Text nachgeschlagen.
  test "#1926: jedes sichtbare Feld auf diesen Cards hat einen Marker" do
    fehlend = []
    ["task:#{@task.id}", @item.uuid, "invoice:#{@invoice.id}"].each do |uuid|
      visit "/dashboard?stack=#{uuid}"
      card = find("[data-uuid='#{uuid}']", wait: 15)
      reiter = card.all("[data-simple-tabs-target='tab']", minimum: 0).map { |r| r["data-name"] }.uniq
      (reiter.presence || [nil]).each do |name|
        card.find("[data-simple-tabs-target='tab'][data-name='#{name}']", match: :first).click if name
        sleep 0.3
        fehlend.concat(felder_ohne_marker(uuid, name))
      end
    end
    assert_empty fehlend, "Felder ohne Marker:\n#{fehlend.join("\n")}"
  end

  def felder_ohne_marker(uuid, reiter)
    page.evaluate_async_script(<<~JS, uuid, reiter.to_s)
        const [uuid, reiter, fertig] = arguments
        import("lib/hilfe_marker_fuer").then(async ({ feldText, ohneZusatz }) => {
          const card = document.querySelector(`[data-uuid='${uuid}']`)
          const felder = [...card.querySelectorAll("input:not([type=hidden]), select, textarea")]
            .filter((f) => f.offsetParent !== null && !f.disabled && f.type !== "file" && f.type !== "checkbox" && f.type !== "radio")
          const ohne = []
          for (const f of felder) {
            const r = feldText(f)
            if (r?.schluessel) continue
            const text = r?.text && ohneZusatz(r.text)
            if (text) {
              const antwort = await fetch(`/help/bezeichnungen?text=${encodeURIComponent(text)}`, { headers: { Accept: "application/json" } })
              const daten = await antwort.json()
              if ((daten.treffer || []).length) continue
            }
            ohne.push(`${uuid}${reiter ? "." + reiter : ""}: ${f.tagName.toLowerCase()}[name=${f.name || "?"}] -> ${text || "(nichts)"}`)
          }
          fertig(ohne)
        })
    JS
  end
end
