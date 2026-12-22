require "application_system_test_case"

# #3048: lib/stack_card_scroll_preserve merkte sich die Scrollposition beim
# ABSENDEN einer Frame-Anfrage und stellte sie nach dem Rendern wieder her —
# wer dazwischen scrollte, wurde zurückgesetzt. Aufgefallen am Test #2325, der
# in der öffentlichen CI mal rot, mal grün war.
class ScrollBeimLaden3048Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Lange Aufgabe", creator: @hans, assignee: @hans, status: :open, description: "Kurz.")
    lang = (1..60).map { |i| "Absatz #{i} der Antwort." }.join("\n\n")
    @antwort = antwort!("Letzte\n\n#{lang}", 2.minutes.ago, parent_type: "Task", parent_id_int: @task.id)
    antwort!("Rückfrage\n\n#{lang}", 1.minute.ago, parent_type: "KnowledgeItem", parent_uuid: @antwort.uuid)
  end

  def antwort!(text, zeit, **eltern)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    r.update_columns(title: nil, published_at: zeit, created_at: zeit, **eltern)
    r
  end

  STAPEL = "document.querySelector('.stack-card .sticky-stapel')".freeze

  def oben = page.evaluate_script("#{STAPEL}.scrollTop")

  # Nebenfaden öffnen; seine Antwort kommt erst, wenn der Test sie freigibt.
  def faden_oeffnen_und_anhalten
    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "#reply_#{@antwort.uuid} .markdown-body", text: "Absatz 60", wait: 10
    page.execute_script(<<~JS)
      const echt = window.fetch
      window.__freigabe = new Promise(r => { window.__weiter = r })
      window.fetch = async (...a) => { const antwort = await echt(...a); window.__haengt = true; await window.__freigabe; return antwort }
      window.__fertig = false
      document.addEventListener("turbo:frame-render", () =>
        requestAnimationFrame(() => requestAnimationFrame(() => { window.__fertig = true })))
    JS
    find("#reply_#{@antwort.uuid} [data-sticky-stapel='nebenfaden'] button[data-action*='disclosure#toggle']").click
    assert page.evaluate_async_script(warten("__haengt")), "Vorbedingung: die Anfrage ist unterwegs"
  end

  def weiterladen
    page.execute_script("window.__weiter()")
    assert page.evaluate_async_script(warten("__fertig")), "Der Faden wurde nicht gerendert"
  end

  def warten(merker)
    "const f = arguments[0], ende = Date.now() + 8000; " \
      "(function g() { if (window.#{merker}) f(true); else if (Date.now() > ende) f(false); else setTimeout(g, 20) })()"
  end

  test "wer beim Laden weiterscrollt, bleibt, wo er ist" do
    faden_oeffnen_und_anhalten
    vorher = oben
    ziel = vorher.positive? ? vorher / 2 : 300
    page.execute_script("#{STAPEL}.scrollTop = #{ziel}")
    gescrollt = oben
    assert_operator (gescrollt - vorher).abs, :>, 100, "Vorbedingung: wirklich gescrollt"
    weiterladen
    assert_in_delta gescrollt, oben, 2.0
  end

  test "ohne eigenes Scrollen bleibt die Position beim Laden stehen (#403)" do
    faden_oeffnen_und_anhalten
    vorher = oben
    assert_operator vorher, :>, 0, "Vorbedingung: Card ist gescrollt"
    weiterladen
    assert_in_delta vorher, oben, 2.0
  end
end
