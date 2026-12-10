require "application_system_test_case"

# #2847 (aus immoOS #1713 übernommen; Hans dort): „Es waren zwei … Cards
# geöffnet und die Hervorhebungen sind auf der ersten Card passiert, von der
# aber nur der Spine sichtbar war. Wäre es möglich, den Zeiger in allen
# passenden Cards des Stacks hervorzuheben. Und ebenso die
# UMSCHALT-Aktivierung der Marker auf den Cards?" (seit #2547: Taste H)
#
# Und: „Wenn ich im Beschriftungsmodus … über ‚Bezeichnung' fahre, erscheint
# kein grüner Kasten; wenn ich über ‚(optional)' fahre, erscheint ein grüner
# Kasten."
#
# Im Kern: zwei Personen-Cards, beide mit dem Reiter „Kommunikation".
class HilfeAlleCards1713Test < ApplicationSystemTestCase
  # Der ERSTE Reiter: Zeigt die Hilfe auf einen anderen Reiter, öffnet der
  # Klick ihn — und die Hilfe folgt dem Reiter (#1677/#1665), tauscht also
  # ihren Inhalt. Das ist hier nicht Gegenstand.
  FELD = "knowledge.person_tabs.master_data".freeze

  setup do
    @hans = create_human(name: "Hans Muster")
    %w[KnowledgeItem Communication HelpCard Task].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    @eins = person("Erika Beispiel")
    @zwei = person("Max Probe")
    HelpCard.create!(key: "ki.master_data", program_body: "Der Reiter :feld:#{FELD}: zeigt die Stammdaten.")
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  # Eine Person bekommt ihre Reiterleiste erst mit einer E-Mail (#849).
  def person(name)
    ki = FileProxy.create(actor: @hans, title: name, item_type: :person, content: "")
    mail = Communication.create!(direction: "inbound", subject: "Post an #{name}",
                                 external_id: "alle-#{SecureRandom.hex(4)}")
    CommunicationMention.create!(communication: mail, mentioned: ki, role: CommunicationMention::ROLES.first)
    ki
  end

  def markierte(klasse)
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".#{klasse}[data-i18n-key='#{FELD}']")]
        .map((el) => el.closest("article.stack-card").dataset.uuid).sort()
    JS
  end

  def zwei_cards_mit_hilfe
    visit "/knowledge_items?stack=#{@eins.uuid},#{@zwei.uuid},help:ki.master_data"
    assert_selector "[data-hilfe-schluessel='#{FELD}']", wait: 20
    assert_selector "article.stack-card [data-i18n-key='#{FELD}']", count: 2, visible: :all, wait: 20
  end

  test "#1713: der Klick hebt die Stelle in BEIDEN Personen-Cards hervor" do
    zwei_cards_mit_hilfe
    find("[data-hilfe-schluessel='#{FELD}']").click
    assert_selector ".hilfe-gezeigt[data-i18n-key='#{FELD}']", count: 2, wait: 5
    assert_equal [@eins.uuid, @zwei.uuid].sort, markierte("hilfe-gezeigt")
  end

  # #2547: Das Leuchten liegt seitdem auf der Taste H (Hilfe-Modus).
  test "#1713: der Hilfe-Modus lässt die Stelle in beiden Cards leuchten" do
    zwei_cards_mit_hilfe
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'h', bubbles: true }))")
    assert_selector ".hilfe-rueckweg[data-i18n-key='#{FELD}']", count: 2, wait: 10
    assert_equal [@eins.uuid, @zwei.uuid].sort, markierte("hilfe-rueckweg")
  end

  test "#1713: der Beschriftungsmodus rahmt die ganze Beschriftung, auch über den Zusatz" do
    visit "/knowledge_items?stack=#{@eins.uuid}"
    karte = "article.stack-card[data-uuid='#{@eins.uuid}']"
    assert_selector karte, wait: 20
    # Eine Beschriftung mit Zusatz als eigenem Kind — wie „Bezeichnung (optional)".
    page.execute_script(<<~JS)
      const dt = document.createElement("dt");
      dt.id = "beschriftung";
      dt.dataset.i18nKey = "knowledge.person_tabs.communication";
      dt.append("Stammdaten ");
      const zusatz = document.createElement("span");
      zusatz.textContent = "(optional)";
      dt.append(zusatz);
      document.querySelector(#{karte.to_json}).querySelector(".markdown-body, section, div").prepend(dt);
    JS
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: '.', ctrlKey: true, bubbles: true }))")
    assert_selector "html[data-ui-inspect='on']", wait: 5

    find("#beschriftung span").hover
    assert_match(/solid/, page.evaluate_script("document.getElementById('beschriftung').style.outline"),
                 "der grüne Rahmen gehört an das ganze <dt>, nicht an den inneren Zusatz")
  end
end
