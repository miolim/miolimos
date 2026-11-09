require "application_system_test_case"

# #2282 (Hans): Nach einer Markierung in einer Antwort sprang die Aufgabe nach
# oben, die frische Markierung war weg. Ursache: Der Live-Broadcast ersetzte
# die Antwortliste durch einen leeren Nachlade-Frame; in der leeren Phase
# kappte der Browser die Scroll-Position. lib/frame_reload_in_place lädt den
# bestehenden Frame stattdessen an Ort und Stelle nach.
class RepliesScroll2282Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Scroll-Probe", creator: @hans, assignee: @hans, status: :open)
    6.times { |i| antwort!(i + 1) }
  end

  def antwort!(nr)
    text = (1..12).map { |j| "Antwort #{nr} Absatz #{j}: " + ("Fülltext " * 25) + "Zielwort#{nr}x#{j}." }.join("\n\n")
    reply = FileProxy.create(actor: @hans, title: "R#{nr}", item_type: :reply, content: text,
                             topics: [], contacts: [], tags: [])
    reply.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id)
    # update! statt update_columns: Erst der Commit löst den Live-Broadcast aus.
    reply.update!(published_at: Time.current + nr)
    reply
  end

  # Lage des Elements im umgebenden Scroll-Container (px ab dessen Oberkante).
  def lage(js_ausdruck)
    page.evaluate_script(<<~JS)
      (() => {
        const el = #{js_ausdruck}
        let s = el.parentElement
        while (s && !(/(auto|scroll)/.test(getComputedStyle(s).overflowY) && s.scrollHeight > s.clientHeight)) s = s.parentElement
        s ||= document.scrollingElement
        const r = el.getBoundingClientRect(), sr = s.getBoundingClientRect()
        return { oben: Math.round(r.top - sr.top), sichtbar: r.top >= sr.top && r.bottom <= sr.bottom, scroll: Math.round(s.scrollTop) }
      })()
    JS
  end

  ABSATZ = %{[...document.querySelectorAll("p")].find(p => p.textContent.includes("Zielwort3x6"))}.freeze

  def zu_antwort_drei_scrollen
    visit "/tasks?stack=task:#{@task.id}"
    find("[data-antworten-nachruecken-target=zaehler]", wait: 10).click
    page.execute_script(<<~JS)
      const karte = [...document.querySelectorAll("[id^=reply_][data-collapsed]")][2]
      karte.querySelector("[data-action*='disclosure#toggle']").click()
    JS
    page.execute_script("#{ABSATZ}.scrollIntoView({ block: 'center' })")
    vorher = lage(ABSATZ)
    assert vorher["sichtbar"]
    assert_operator vorher["scroll"], :>, 100
    vorher
  end

  test "Markierung in einer aelteren Antwort: Ansicht bleibt stehen, Markierung sichtbar" do
    vorher = zu_antwort_drei_scrollen
    page.execute_script(<<~JS)
      const p = #{ABSATZ}
      const node = [...p.childNodes].find(n => n.nodeType === 3 && n.textContent.includes("Zielwort3x6"))
      const i = node.textContent.indexOf("Zielwort3x6")
      const r = document.createRange(); r.setStart(node, i); r.setEnd(node, i + 11)
      const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r)
      document.dispatchEvent(new Event("selectionchange"))
    JS
    find(".selection-highlight-bar button.bg-amber-200").click
    assert page.has_css?("mark", text: "Zielwort3x6", wait: 10)

    nachher = lage(%{document.querySelector("mark")})
    assert nachher["sichtbar"], "die frische Markierung muss im Blick bleiben"
    assert_in_delta vorher["scroll"], nachher["scroll"], 2
    assert_in_delta vorher["oben"], lage(ABSATZ)["oben"], 2
  end

  test "Neue Antwort trifft ein, waehrend man weiter oben liest: Ansicht bleibt stehen" do
    vorher = zu_antwort_drei_scrollen
    antwort!(7)
    assert page.has_text?("Zielwort7x1", wait: 10)
    # Die Korrektur läuft zwei Bildwechsel nach dem Einsetzen — kurz warten,
    # bis die Lage zur Ruhe kommt.
    nachher = nil
    Timeout.timeout(3) do
      nachher = lage(ABSATZ)
      sleep 0.05 until (nachher = lage(ABSATZ))["oben"].between?(vorher["oben"] - 2, vorher["oben"] + 2)
    rescue Timeout::Error
      nil
    end
    nachher = lage(ABSATZ)
    assert nachher["sichtbar"]
    assert_in_delta vorher["oben"], nachher["oben"], 2
  end
end
