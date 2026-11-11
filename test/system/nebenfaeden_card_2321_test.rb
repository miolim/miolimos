require "application_system_test_case"

# #2321 (Hans): Nebenfäden-Card im Browser — öffnen, Inline-Zeilen weichen den
# Marken, Marke springt zum Faden, Folgen beim Scrollen, Ordnung umschalten,
# in einem Faden antworten.
class NebenfaedenCard2321Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    fuell = (1..40).map { |i| "Fülltext-Absatz #{i}." }.join("\n\n")
    @task = Task.create!(title: "Feed-Probe", creator: @hans, assignee: @hans, status: :open,
                         description: "Oben ==gelb|der Anfang==^aaaa0001.\n\n#{fuell}\n\nUnten ==gelb|das Ende==^bbbb0002.\n")
    antwort!("Frage oben", anker: "aaaa0001", zeit: 2.minutes.ago)
    antwort!("Frage unten", anker: "bbbb0002", zeit: 1.minute.ago)
  end

  def antwort!(text, anker:, zeit:)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    r.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id, bezug_anker: anker,
                     published_at: zeit, created_at: zeit)
  end

  def feed_oeffnen
    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "[data-uuid='task:#{@task.id}'] [data-stelle-faden='aaaa0001']", wait: 10
    find("[data-uuid='task:#{@task.id}'] [data-blade-link-kind-value='nebenfaeden']").click
    assert_selector "[data-uuid='faeden:task-#{@task.id}'] [data-feed-ziel='task-#{@task.id}_bbbb0002']", wait: 10
  end

  test "öffnen: Inline-Zeilen weichen Marken, Marke springt zum Faden, Feed folgt" do
    feed_oeffnen
    quelle = "[data-uuid='task:#{@task.id}']"
    feed   = "[data-uuid='faeden:task-#{@task.id}']"

    # Inline-Zeilen aus, Marken an.
    assert_no_selector "#{quelle} [data-stelle-faden='aaaa0001']", visible: true
    assert_selector "#{quelle} sup.faden-marke[data-faden-ziel='task-#{@task.id}_aaaa0001']", text: "↳1", visible: true

    # Oben sichtbar → erster Faden im Blick, der untere nicht.
    assert_selector "#{feed} [data-feed-ziel='task-#{@task.id}_aaaa0001'].feed-im-blick", wait: 5
    assert_no_selector "#{feed} [data-feed-ziel='task-#{@task.id}_bbbb0002'].feed-im-blick"

    # Quelle ans Ende scrollen (Maus nicht über dem Feed) → der untere ist im Blick.
    page.execute_script(%{document.querySelector("#{quelle} .overflow-y-auto").scrollTop = 1e6})
    assert_selector "#{feed} [data-feed-ziel='task-#{@task.id}_bbbb0002'].feed-im-blick", wait: 5

    # Marke anklicken → der Faden leuchtet im Feed auf.
    find("#{quelle} sup.faden-marke[data-faden-ziel='task-#{@task.id}_bbbb0002']").click
    assert_selector "#{feed} [data-feed-ziel='task-#{@task.id}_bbbb0002'].feed-angesprungen", wait: 5

    # Die Antworten der Fäden laden im Feed.
    within(feed) { assert_text "Frage unten", wait: 10 }
  end

  test "Ordnung umschalten: zeitlich setzt Klasse und Cookie, bleibt nach dem Neuladen" do
    feed_oeffnen
    feed = "[data-uuid='faeden:task-#{@task.id}']"
    find("#{feed} [data-action*='nebenfaden-feed#ordnungWechseln']").click
    assert_selector "#{feed} .nebenfaden-feed-liste.feed-zeitlich", wait: 5

    visit "/tasks?stack=task:#{@task.id},faeden:task-#{@task.id}"
    assert_selector "#{feed} .nebenfaden-feed-liste.feed-zeitlich", wait: 10
    # Zeitlich: der jüngere (unten) steht vorn.
    erster = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("#{feed} .feed-eintrag")]
        .sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top)[0].dataset.feedZiel
    JS
    assert_equal "task-#{@task.id}_bbbb0002", erster
  end

  # #2321 R1 (Hans): „zur Antwort" bei zugeklapptem Antworten-Bereich — die
  # Antwort liegt zusätzlich im Stapel älterer Antworten und ist selbst zu.
  test "zur Antwort legt die Antwort frei: Bereich, Stapel, Karte" do
    alt = nil
    [5, 4, 3].each_with_index do |min, i|
      r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Hauptantwort #{i + 1}",
                           topics: [], contacts: [], tags: [])
      r.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id,
                       published_at: min.minutes.ago, created_at: min.minutes.ago)
      alt ||= r
    end
    nf = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Rückfrage", topics: [], contacts: [], tags: [])
    nf.update_columns(title: nil, parent_type: "KnowledgeItem", parent_uuid: alt.uuid, published_at: 1.minute.ago)

    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "#task_replies_#{@task.id}", wait: 10
    page.execute_script(%{localStorage.setItem("task.#{@task.id}.replies", "true")})
    feed_oeffnen
    quelle = "[data-uuid='task:#{@task.id}']"
    assert_selector "#{quelle} #reply_#{alt.uuid}", visible: :hidden
    assert_selector "#{quelle} #task_replies_#{@task.id}[data-collapsed='true']"

    find("[data-uuid='faeden:task-#{@task.id}'] [data-feed-ziel='nf_#{alt.uuid}'] [data-action*='nebenfaden-feed#zurQuelle']").click
    assert_selector "#{quelle} #task_replies_#{@task.id}[data-collapsed='false']", wait: 5
    assert_selector "#{quelle} #reply_#{alt.uuid}[data-collapsed='false']", visible: true, wait: 5
    within("#{quelle} #reply_#{alt.uuid}") { assert_text "Hauptantwort 1" }
  end

  test "im Feed antworten: die Antwort hängt am Faden" do
    feed_oeffnen
    eintrag = find("[data-uuid='faeden:task-#{@task.id}'] [data-feed-ziel='task-#{@task.id}_aaaa0001']")
    within(eintrag) do
      find(".cm-content", wait: 10).send_keys("Antwort aus dem Feed")
      find("button[type=submit][value='']").click
    end
    assert_selector "[data-uuid='faeden:task-#{@task.id}'] [data-feed-ziel='task-#{@task.id}_aaaa0001'] [id^='reply_']",
                    text: "Antwort aus dem Feed", wait: 10
    am_faden = KnowledgeItem.replies.where(parent_type: "Task", parent_id_int: @task.id, bezug_anker: "aaaa0001")
    assert_equal ["Antwort aus dem Feed", "Frage oben"], am_faden.map { |r| r.body.strip }.sort
  end
end
