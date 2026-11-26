require "application_system_test_case"

# #2493 (Hans): Cards am Rücken (Spine) an eine andere Stelle im Stack ziehen.
# Der erste Versuch (#298) wurde wegen seiner Nebeneffekte zurückgebaut.
# Dieser Test hält deshalb vor allem fest, was beim Ziehen NICHT passieren
# darf: Die echten Cards bleiben bis zum Loslassen, wo sie sind; ein Klick
# bleibt ein Klick; Escape schließt keine Card.
class StackZiehen2493Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "Task", %w[read create update])
    @tasks = 3.times.map { |i| Task.create!(title: "Aufgabe #{i + 1}", creator: @hans, assignee: @hans, status: :open) }
    login_as(@hans)
    page.driver.resize_window(1600, 900)
    visit "/tasks?stack=list:tasks,#{id(0)},#{id(1)},#{id(2)}"
    assert_selector ".stack-card[data-uuid='#{id(2)}']", wait: 10
    assert_equal anfang, uuids
    # Die Card ganz rechts ist nach dem Laden aktiv; kurz warten, bis der
    # Stack zur Ruhe gekommen ist (Rollen zur letzten Card).
    assert_selector ".stack-card[data-uuid='#{id(2)}'][data-active='true']", wait: 5
  end

  def id(i) = "task:#{@tasks[i].id}"
  def anfang = ["list:tasks", id(0), id(1), id(2)]

  def uuids
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#blade_stack_container .stack-card")).map(c => c.dataset.uuid)
    JS
  end

  def maus = page.driver.browser.mouse

  # Mitte des Rückens, ein gutes Stück unter den Knöpfen am Kopf.
  def ruecken(uuid)
    r = page.evaluate_script(<<~JS)
      (() => { const b = document.querySelector(".stack-card[data-uuid='#{uuid}'] .stack-spine").getBoundingClientRect()
               return [b.left + b.width / 2, b.top + Math.min(b.height - 60, 320)] })()
    JS
    r.map(&:to_f)
  end

  # Reihenfolge, die nach dem Loslassen gälte (die Streifen selbst ordnen
  # sich seit Runde 2 nicht mehr um).
  def streifen
    page.evaluate_script("document.querySelector('[data-stack-zieh-lage]')?.dataset.vorschau")&.split(",")
  end

  # Die festen Streifen (ohne den gezogenen) von links nach rechts.
  def feste_streifen
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("[data-stack-zieh-streifen]:not([data-gezogen])"))
           .sort((a, b) => parseFloat(a.style.left) - parseFloat(b.style.left))
           .map(s => s.dataset.stackZiehStreifen)
    JS
  end

  def links_von(sel) = page.evaluate_script("parseFloat(document.querySelector(#{sel.to_json}).style.left)")

  def aktiv = page.evaluate_script("document.querySelector('#blade_stack_container .stack-card[data-active=\"true\"]')?.dataset.uuid")

  # Anfassen und so weit bewegen, dass es ein Ziehen ist.
  def anfassen(uuid)
    x, y = ruecken(uuid)
    maus.move(x: x, y: y)
    maus.down
    maus.move(x: x + 10, y: y, steps: 3)
    assert_selector "[data-stack-zieh-lage]", wait: 5
    [x + 10, y]
  end

  test "Ziehen setzt die Card um: Stack bis zum Loslassen unberuehrt, danach Fokus und Adresse" do
    x, y = anfassen(id(2))
    assert_equal 4, page.all("[data-stack-zieh-streifen]").size
    assert_selector "[data-stack-zieh-streifen='#{id(2)}'][data-gezogen]"
    assert_selector "html[data-karten-ziehen] .stack-card[data-uuid='#{id(2)}'][data-zieh-quelle]"
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless streifen == anfang }
    assert_selector "[data-stack-zieh-marke][hidden]", visible: :all

    # Zwei Rückenbreiten nach links: von Stelle 3 auf Stelle 1.
    maus.move(x: x - 56, y: y, steps: 6)
    assert_equal ["list:tasks", id(2), id(0), id(1)], streifen
    assert_equal anfang, uuids, "der echte Stack bleibt während des Ziehens, wie er ist"

    maus.up
    assert_no_selector "[data-stack-zieh-lage]", wait: 5
    assert_no_selector "html[data-karten-ziehen]"
    assert_no_selector "[data-zieh-quelle]"
    assert_equal ["list:tasks", id(2), id(0), id(1)], uuids
    assert_selector ".stack-card[data-uuid='#{id(2)}'][data-active='true']", wait: 5
    assert_includes URI.decode_www_form_component(page.current_url), "stack=list:tasks,#{id(2)},#{id(0)},#{id(1)}"
    assert_equal 4, page.all("#blade_stack_container .stack-card").size, "keine Card verloren oder gedoppelt"
  end

  # Hans: „nach dem Loslassen den Card-Rücken noch einen Augenblick violett
  # lassen“. Der abgelegte Rücken ist danach violett, obwohl die Card fokussiert
  # ist (die Fokusfarbe muss also verlieren), und wird danach wieder normal.
  test "nach dem Loslassen bleibt der Ruecken einen Augenblick violett" do
    x, y = anfassen(id(2))
    maus.move(x: x - 56, y: y, steps: 6)
    maus.up
    assert_selector ".stack-card[data-uuid='#{id(2)}'][data-active='true'][data-zieh-nachklang='']", wait: 5
    farbe = -> { page.evaluate_script("getComputedStyle(document.querySelector(\".stack-card[data-uuid='#{id(2)}'] .stack-spine\")).backgroundColor") }
    assert_equal "rgb(167, 139, 250)", farbe.call
    assert_no_selector "[data-zieh-nachklang]", wait: 5
    refute_equal "rgb(167, 139, 250)", farbe.call
  end

  # Hans (26.11.): „Den Platz des Spines, von dem man startet, durch einen
  # grauen Platzhalter kennzeichnen/freihalten.“ Die Reihe ordnet sich nicht
  # um; der Platzhalter bleibt an der Startstelle, die Marke zeigt die Kante.
  test "Startplatz bleibt als Platzhalter frei, die Reihe bleibt stehen" do
    x, y = anfassen(id(2))
    assert_selector "[data-stack-zieh-platzhalter]"
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless feste_streifen == anfang - [id(2)] }
    platz = links_von("[data-stack-zieh-platzhalter]")
    nachbar = links_von("[data-stack-zieh-streifen='#{id(1)}']")
    assert_in_delta 28, platz - nachbar, 0.5, "Platzhalter sitzt rechts neben dem linken Nachbarn"

    maus.move(x: x - 28, y: y, steps: 4)   # einen nach links
    assert_equal ["list:tasks", id(0), id(2), id(1)], streifen
    assert_selector "[data-stack-zieh-streifen='#{id(1)}'][data-ziel]"
    assert_equal platz, links_von("[data-stack-zieh-platzhalter]"), "Platzhalter wandert nicht mit"
    assert_equal nachbar, links_von("[data-stack-zieh-streifen='#{id(1)}']"), "Nachbar bleibt stehen"
    assert_in_delta nachbar, links_von("[data-stack-zieh-marke]"), 0.5, "Marke an der linken Kante des Nachbarn"

    maus.move(x: x, y: y, steps: 4)        # zurück auf den Platzhalter
    assert_equal anfang, streifen
    assert_selector "[data-stack-zieh-marke][hidden]", visible: :all
    maus.up
    assert_equal anfang, uuids
  end

  test "ganz nach rechts und ganz nach links, auch ueber die Enden hinaus" do
    x, y = anfassen(id(0))
    maus.move(x: x + 900, y: y, steps: 8)
    assert_equal ["list:tasks", id(1), id(2), id(0)], streifen
    maus.up
    assert_equal ["list:tasks", id(1), id(2), id(0)], uuids

    assert_selector ".stack-card[data-uuid='#{id(0)}'][data-active='true']", wait: 5
    x, y = anfassen(id(0))
    maus.move(x: 5, y: y, steps: 8)
    maus.up
    assert_equal [id(0), "list:tasks", id(1), id(2)], uuids
  end

  test "Escape bricht ab und schliesst keine Card" do
    x, y = anfassen(id(2))
    maus.move(x: x - 56, y: y, steps: 4)
    page.driver.browser.keyboard.type(:Escape)
    assert_no_selector "[data-stack-zieh-lage]", wait: 5
    maus.up
    assert_equal anfang, uuids
    assert_equal id(2), aktiv
  end

  test "ein Klick ohne Bewegung bleibt ein Klick" do
    x, y = ruecken(id(0))
    maus.click(x: x, y: y)
    assert_selector ".stack-card[data-uuid='#{id(0)}'][data-active='true']", wait: 5
    assert_no_selector "[data-stack-zieh-lage]"
    assert_equal anfang, uuids
  end

  test "Loslassen an derselben Stelle: Fokus, eingeklappte Card klappt auf, kein Umhaengen" do
    page.execute_script("document.querySelector(\".stack-card[data-uuid='#{id(1)}']\").dataset.collapsed = 'true'")
    assert_selector ".stack-card[data-uuid='#{id(1)}'][data-collapsed='true']"
    anfassen(id(1))
    maus.up
    assert_no_selector "[data-stack-zieh-lage]", wait: 5
    assert_selector ".stack-card[data-uuid='#{id(1)}'][data-active='true']", wait: 5
    assert_no_selector ".stack-card[data-uuid='#{id(1)}'][data-collapsed='true']"
    assert_equal anfang, uuids
  end

  test "die Knoepfe am Ruecken ziehen nicht" do
    x, y = page.evaluate_script(<<~JS).map(&:to_f)
      (() => { const b = document.querySelector(".stack-card[data-uuid='#{id(1)}'] .stack-spine button").getBoundingClientRect()
               return [b.left + b.width / 2, b.top + b.height / 2] })()
    JS
    maus.move(x: x, y: y)
    maus.down
    maus.move(x: x + 40, y: y, steps: 4)
    assert_no_selector "[data-stack-zieh-lage]"
    maus.up
    assert_equal anfang, uuids
  end
end
