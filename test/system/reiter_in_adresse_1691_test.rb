require "application_system_test_case"

# #2847 (aus immoOS #1691 übernommen; Hans dort): „Im Moment kennt der Stack
# die Tabs nicht … Das führt dazu, dass in diesem Stack bei einem erneuten
# Anmelden in der vorletzten Card die Details angezeigt werden, in der letzten
# Card aber die Hilfe für den Reiter … aufgerufen wurde."
#
# Gegangen wird genau dieser Weg — im Kern an der Personen-Card (Reiter
# Stammdaten/Kommunikation): Reiter wechseln, Hilfe öffnen, abmelden, neu
# anmelden — und beide Cards sind einig. Dazu die Regeln a) (erster Reiter
# nicht in der Adresse) und b) (Reiterwechsel ist kein Verlaufsschritt).
class ReiterInAdresse1691Test < ApplicationSystemTestCase
  setup do
    @hans = create_human(name: "Hans Muster")
    # `Actor` update: der Server-Snapshot des Stacks läuft über dieses Recht.
    %w[KnowledgeItem Communication HelpCard Task Actor].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    @erika = FileProxy.create(actor: @hans, title: "Erika Beispiel", item_type: :person, content: "")
    # Eine Person bekommt ihre Reiterleiste erst mit einer E-Mail (#849).
    mail = Communication.create!(direction: "inbound", subject: "Testpost",
                                 external_id: "reiter-#{SecureRandom.hex(4)}")
    CommunicationMention.create!(communication: mail, mentioned: @erika, role: CommunicationMention::ROLES.first)
    HelpCard.create!(key: "ki.master_data",   program_body: "Erklärung zu den Stammdaten.")
    HelpCard.create!(key: "ki.communication", program_body: "Erklärung zur Kommunikation.")
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  def karte = "article.stack-card[data-uuid='#{@erika.uuid}']"
  def reiter_klicken(name) = find("#{karte} button[data-simple-tabs-target='tab'][data-name='#{name}']").click
  def offener_reiter = page.evaluate_script("document.querySelector(#{karte.to_json}).querySelector('[data-simple-tabs-target=\"panel\"]:not(.hidden)').dataset.name")
  def adresse = page.evaluate_script("new URL(window.location.href).searchParams.get('stack')")
  def hilfe_uuid = page.evaluate_script("document.querySelector('article.stack-card[data-uuid^=\"help:\"]')?.dataset.uuid ?? null")
  def stapel = "window.Stimulus.getControllerForElementAndIdentifier(document.querySelector('[data-controller~=\"blade-stack\"]'), 'blade-stack')"

  # Die Adresse wird per replaceState geschrieben — Capybara wartet darauf
  # über assert_current_url nicht zuverlässig, deshalb ein eigenes Warten.
  def assert_adresse(erwartet, meldung = nil)
    assert page.document.synchronize(5, errors: [Minitest::Assertion]) {
      assert_equal erwartet, adresse, meldung
      true
    }
  end

  test "#1691: der Reiterwechsel schreibt die Adresse fort — der erste Reiter bleibt weg (a)" do
    visit "/dashboard?stack=#{@erika.uuid}"
    assert_selector "#{karte} [data-simple-tabs-target='tab'][data-name='communication']", wait: 20
    assert_equal @erika.uuid, adresse

    reiter_klicken("communication")
    assert_adresse "#{@erika.uuid}.communication"

    reiter_klicken("master_data")
    assert_adresse @erika.uuid, "erster Reiter: Adresse wie vorher"
  end

  test "#1691: die Adresse gewinnt beim Laden" do
    visit "/dashboard?stack=#{@erika.uuid}.communication"
    assert_selector "#{karte} [data-simple-tabs-target='panel'][data-name='communication']:not(.hidden)", wait: 20
    assert_equal "communication", offener_reiter
  end

  test "#1691: nach Abmelden und Neu-Anmelden zeigen Card und Hilfe denselben Reiter" do
    visit "/dashboard?stack=list:dashboard,#{@erika.uuid}"
    assert_selector "#{karte} [data-simple-tabs-target='tab'][data-name='communication']", wait: 20
    reiter_klicken("communication")
    find("#{karte} button.spine-hilfe-icon").click
    assert_text "Erklärung zur Kommunikation.", wait: 10
    assert_adresse "list:dashboard,#{@erika.uuid}.communication,help:ki.communication"

    # Der Stack schreibt seinen Stand beim Verlassen der Seite zum Server
    # (turbo:before-visit → Snapshot, fire-and-forget). Im Testbrowser bricht
    # die Navigation diesen Aufruf ab — deshalb wird hier derselbe Aufruf mit
    # dem Trail des Stacks abgewartet; der INHALT kommt aus dem Stack und muss
    # den Reiter tragen.
    gespeichert = page.evaluate_async_script(<<~JS)
      const fertig = arguments[arguments.length - 1];
      const c = #{stapel};
      import("lib/stack_snapshot_sync")
        .then(({ StackSnapshotSync }) =>
          StackSnapshotSync.pushSnapshot(c._effectiveHistoryKey(), { trail: c.trail, current: c.currentIndex }, "/dashboard"))
        .then(fertig, () => fertig(null));
    JS
    assert gespeichert, "Snapshot gespeichert"
    assert StackSnapshot.where(actor: @hans).any? { |x| Array(x.trail.last).include?("#{@erika.uuid}.communication") }

    # Abmelden und ein NEUER Browser: Ohne das Leeren trüge der
    # sessionStorage den Reiter, und der Server-Snapshot wäre nie gefragt.
    page.driver.browser.cookies.clear
    page.execute_script("sessionStorage.clear(); localStorage.clear()")
    login_as(@hans)
    visit "/dashboard"
    assert_selector "#{karte} [data-simple-tabs-target='panel'][data-name='communication']:not(.hidden)", wait: 20
    assert_selector "article.stack-card[data-uuid='help:ki.communication']", wait: 10
    assert_equal "help:ki.communication", hilfe_uuid, "… und die Hilfe daneben auch"
    assert_text "Erklärung zur Kommunikation."
    assert_includes adresse, "#{@erika.uuid}.communication", "die Adresse nennt den Reiter sofort"
  end

  test "#1691: ein Reiterwechsel ist kein Schritt im Card-Verlauf (b)" do
    visit "/dashboard?stack=#{@erika.uuid}"
    assert_selector "#{karte} [data-simple-tabs-target='tab'][data-name='communication']", wait: 20
    vorher = page.evaluate_script("#{stapel}.trail.length")

    reiter_klicken("communication")
    assert_adresse "#{@erika.uuid}.communication"
    reiter_klicken("master_data")
    assert_adresse @erika.uuid
    assert_equal vorher, page.evaluate_script("#{stapel}.trail.length")
  end
end
