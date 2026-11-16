require "application_system_test_case"

# #2325 (Hans): Sticky-Stapel in der Aufgaben-Card — Titel, Antworten-Kopf,
# Zeile „ältere Antworten", Kopf der offenen Antwort, Kopf des offenen
# Nebenfadens kleben lückenlos untereinander; ein zweizeiliger Titel schiebt
# alles darunter mit; Einklappen lässt die geklickte Zeile stehen.
class StickyStapel2325Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Ein sehr langer Aufgabentitel, der in der Card " * 3, creator: @hans,
                         assignee: @hans, status: :open, description: "Kurz.")
    lang = (1..60).map { |i| "Absatz #{i} der Antwort." }.join("\n\n")
    antwort!("Erste Antwort", 3.minutes.ago)
    @a = antwort!("Mitte\n\n#{lang}", 2.minutes.ago)
    @b = antwort!("Letzte\n\n#{lang}", 1.minute.ago)
    # R2: In der Rückfrage eine markierte Stelle mit eigenem Faden — Faden im
    # Faden, die innerste Antwort liegt auf Ebene 2.
    @nf = antwort!("Rückfrage ==gelb|hier genauer==^cccc0003.\n\n#{lang}", 30.seconds.ago, eltern: @b)
    @tief = antwort!("Ganz innen\n\n#{lang}", 20.seconds.ago, eltern: @nf, anker: "cccc0003")
  end

  def antwort!(text, zeit, eltern: nil, anker: nil)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = eltern ? { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid } : { parent_type: "Task", parent_id_int: @task.id }
    sp[:bezug_anker] = anker if anker
    r.update_columns(title: nil, published_at: zeit, created_at: zeit, **sp)
    r
  end

  def card = "[data-uuid='task:#{@task.id}']"

  def oben(sel)
    page.evaluate_script(%{document.querySelector("#{sel}").getBoundingClientRect().top})
  end

  def grau(sel)
    page.evaluate_script(%{getComputedStyle(document.querySelector("#{sel}")).backgroundColor})
  end

  def unten(sel)
    page.evaluate_script(%{document.querySelector("#{sel}").getBoundingClientRect().bottom})
  end

  def scrolle_zu(sel, versatz)
    page.execute_script(<<~JS)
      const s = document.querySelector("#{card} .sticky-stapel")
      const z = document.querySelector("#{sel}")
      s.scrollTop += z.getBoundingClientRect().top - s.getBoundingClientRect().top + #{versatz}
    JS
  end

  test "Köpfe kleben lückenlos unter dem (zweizeiligen) Titel, Einklappen springt nicht" do
    visit "/tasks?stack=task:#{@task.id}"
    titel   = "#{card} [data-sticky-stapel='titel']"
    bereich = "#{card} [data-sticky-stapel='antworten']"
    stapel  = "#{card} [data-sticky-stapel='stapel']"
    kopf_b  = "#{card} #reply_#{@b.uuid} > [data-sticky-stapel='antwort']"
    assert_selector kopf_b, wait: 10
    assert_operator page.evaluate_script(%{document.querySelector("#{titel}").offsetHeight}), :>, 50, "Vorbedingung: Titel zweizeilig"

    # Mitten in die letzte (offene) Antwort scrollen.
    scrolle_zu("#{card} #reply_#{@b.uuid}", 400)
    assert_in_delta unten(titel), oben(bereich), 1.0, "Antworten-Kopf direkt unter dem Titel"
    assert_in_delta unten(bereich), oben(stapel), 1.0, "Stapel-Zeile direkt darunter"
    assert_in_delta unten(stapel), oben(kopf_b), 1.0, "Kopf der Antwort klebt direkt darunter"
    # R1 (Hans): Die Statuszeile „(x/y) Datum Wörter" klebt mit.
    assert_selector kopf_b, text: %r{\(3/3\)\s+\d{2}\.\d{2}\.\d{4}, \d{2}:\d{2}\s+· \d+ }

    # Den Nebenfaden der Antwort aufklappen und hineinscrollen.
    find("#{card} #reply_#{@b.uuid} [data-sticky-stapel='nebenfaden'] button[data-action*='disclosure#toggle']").click
    within("#{card} #reply_#{@b.uuid}") { assert_text "Rückfrage", wait: 10 }
    assert_selector "#{card} #reply_#{@nf.uuid} .markdown-body", text: "Absatz 60", wait: 10
    nf_kopf = "#{card} #reply_#{@b.uuid} [data-sticky-stapel='nebenfaden']"
    scrolle_zu("#{card} #nebenfaden_#{@b.uuid}", 500)
    assert_in_delta unten(kopf_b), oben(nf_kopf), 1.0, "Nebenfaden-Kopf klebt unter dem Antwort-Kopf"

    # R2: Die Antwort IM Nebenfaden klebt auch, darunter.
    kopf_nf = "#{card} #reply_#{@nf.uuid} > [data-sticky-stapel='antwort']"
    scrolle_zu("#{card} #reply_#{@nf.uuid}", 600)
    assert_in_delta unten(nf_kopf), oben(kopf_nf), 1.0, "Antwort im Nebenfaden klebt unter dessen Kopf"
    # R3 (Hans): überall dasselbe Grau wie die Antworten-Zeile (slate-50).
    assert_equal grau(bereich), grau(kopf_b)
    assert_equal grau(bereich), grau(nf_kopf)
    assert_equal grau(bereich), grau(kopf_nf)

    # R2: Faden im Faden. Ab Ebene 2 kleben nur die innersten zwei Ebenen.
    stelle = "#{card} #reply_#{@nf.uuid} [data-stelle-faden='cccc0003']"
    find("#{stelle} [data-sticky-stapel='nebenfaden'] button[data-action*='disclosure#toggle']").click
    within(stelle) { assert_text "Ganz innen", wait: 10 }
    # Erst wenn der ganze Inhalt da ist, ist die Card lang genug — sonst kappt
    # der Browser das Scrollen, und Ebene 2 klebt noch nicht (dieselbe Falle
    # wie oben beim Nebenfaden; flatterte unter Last und allein 3 von 5).
    assert_selector "#{card} #reply_#{@tief.uuid} .markdown-body", text: "Absatz 60", wait: 10
    kopf_tief = "#{card} #reply_#{@tief.uuid} > [data-sticky-stapel='antwort']"
    scrolle_zu("#{card} #reply_#{@tief.uuid}", 400)
    assert_selector "#{kopf_b}[data-stapel-weg]", visible: :all, wait: 5
    assert_selector "#{nf_kopf}[data-stapel-weg]", visible: :all
    assert_in_delta unten(stapel), oben(kopf_nf), 1.0, "Ebene 1 rückt unter die Antworten-Zeilen"
    assert_in_delta unten(kopf_nf), oben("#{stelle} > [data-sticky-stapel='nebenfaden']"), 1.0
    assert_in_delta unten("#{stelle} > [data-sticky-stapel='nebenfaden']"), oben(kopf_tief), 1.0, "Ebene 2 klebt innen"
    assert_equal grau(bereich), grau(kopf_tief)

    # Zurück in die Antwort der Ebene 1, hinter den inneren Faden: Ebene 0
    # klebt wieder.
    scrolle_zu("#{card} #reply_#{@nf.uuid} > div > div > div > .markdown-body > p:last-of-type", -200)
    assert_no_selector "#{kopf_b}[data-stapel-weg]", visible: :all, wait: 5
    assert_in_delta unten(nf_kopf), oben(kopf_nf), 1.0

    # Antwort einklappen, während ihr Kopf klebt: Er bleibt, wo er war.
    vorher = oben(kopf_b)
    find("#{kopf_b} button[data-action*='disclosure#toggle']").click
    assert_selector "#{card} #reply_#{@b.uuid}[data-collapsed='true']"
    assert_in_delta vorher, oben(kopf_b), 1.0, "Kopf springt beim Einklappen nicht"
  end
end
