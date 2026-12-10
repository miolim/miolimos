require "application_system_test_case"

# #1720 (aus immoOS #1716; Hans dort): „… alle Marker, die in der Hilfe-Card
# erwähnt werden, [bekommen] einen leichten blauen Hintergrundschatten … Dann
# kann ich diese Marker auf der Inhalts-Card anklicken und sie werden auf der
# Hilfe-Card entsprechend in den Fokus gescrollt und gehighlighted."
#
# #2847 (aus immoOS #2547 übernommen; Hans dort: „Nee, a) müssen wir anders
# lösen" — „Ok, bitte mit H bauen, den Rest wie vorgeschlagen"): Das Leuchten
# liegt nicht mehr auf der gehaltenen Umschalttaste (Umschalt+Klick ist das
# Öffnen-Menü), sondern auf dem Hilfe-Modus — Taste H an, H oder Esc aus. Und
# es geht auch OHNE offene Hilfe-Card: Ein Klick öffnet sie und springt zur
# Stelle.
#
# Die Tasten kommen als DOM-Ereignisse — gemessen wird, was Hans sieht: der
# Schein auf der Nachbar-Card und die Hervorhebung in der Hilfe.
class HilfeRueckweg1716Test < ApplicationSystemTestCase
  FELD = "tasks.list_search_placeholder".freeze

  setup do
    @hans = create_human(name: "Hans Muster")
    %w[KnowledgeItem HelpCard Task].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    HelpCard.create!(key: "list:tasks", user_body: "Erst :feld:#{FELD}:, dann nochmal :feld:#{FELD}:.")
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  def mit_hilfe
    visit "/tasks?stack=list:tasks,help:list:tasks"
    assert_selector "[data-hilfe-schluessel='#{FELD}']", count: 2, wait: 20
  end

  def taste(key, ziel: "document")
    page.execute_script("#{ziel}.dispatchEvent(new KeyboardEvent('keydown', { key: '#{key}', bubbles: true }))")
  end

  def leuchtend
    page.evaluate_script("[...document.querySelectorAll('.hilfe-rueckweg')].map((el) => el.dataset.i18nKey)")
  end

  # Einfacher Klick auf das leuchtende Ziel; liefert, ob ein anderer Handler den Klick noch sah.
  def klick_aufs_ziel
    page.evaluate_script(<<~JS)
      (() => {
        const ziel = document.querySelector('.hilfe-rueckweg');
        let durch = false;
        const spion = () => { durch = true };
        ziel.addEventListener('click', spion);
        ziel.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, button: 0 }));
        ziel.removeEventListener('click', spion);
        return durch;
      })()
    JS
  end

  def gezeigte_stelle
    page.evaluate_script(<<~JS)
      (() => {
        const alle = [...document.querySelectorAll("[data-hilfe-schluessel='#{FELD}']")];
        return alle.findIndex((el) => el.classList.contains('hilfe-gezeigt'));
      })()
    JS
  end

  test "#2547: H schaltet den Hilfe-Modus an, H und Esc wieder aus; Umschalt allein tut nichts" do
    mit_hilfe
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Shift', shiftKey: true, bubbles: true }))")
    # Gegenprobe ohne Warten: der Modus schaltet synchron (der Hinweis steht sofort).
    assert_no_selector "[data-hilfe-modus-hinweis]", wait: 0
    assert_empty leuchtend, "Umschalt bleibt dem Öffnen-Menü"

    taste("h")
    assert_selector ".hilfe-rueckweg[data-i18n-key='#{FELD}']", count: 1, wait: 10
    assert_equal [FELD], leuchtend, "die Stelle auf der Nachbar-Card leuchtet — einmal, auch bei zwei Erwähnungen"
    assert_selector "[data-hilfe-modus-hinweis]"
    taste("h")
    assert_no_selector ".hilfe-rueckweg", wait: 5
    assert_no_selector "[data-hilfe-modus-hinweis]"

    taste("h")
    assert_selector ".hilfe-rueckweg", wait: 10
    taste("Escape")
    assert_no_selector ".hilfe-rueckweg", wait: 5
  end

  test "#1716/#2547: Klick springt in die offene Hilfe, der nächste Klick zur nächsten Erwähnung" do
    mit_hilfe
    taste("h")
    assert_selector ".hilfe-rueckweg", wait: 10

    refute klick_aufs_ziel, "der Klick gehört der Hilfe — die Card darf ihn nicht mehr sehen"
    assert_equal 0, gezeigte_stelle, "erste Erwähnung hervorgehoben"

    klick_aufs_ziel
    assert_equal 1, gezeigte_stelle, "zweiter Klick: zweite Erwähnung"

    klick_aufs_ziel
    assert_equal 0, gezeigte_stelle, "und wieder von vorn"
  end

  test "#2547: ohne offene Hilfe leuchtet die Stelle, der Klick öffnet die Hilfe an der Stelle" do
    visit "/tasks?stack=list:tasks"
    assert_selector "article.stack-card[data-uuid='list:tasks'] [data-i18n-key='#{FELD}']", wait: 20
    taste("h")
    assert_selector ".hilfe-rueckweg[data-i18n-key='#{FELD}']", wait: 10

    klick_aufs_ziel
    assert_selector "article.stack-card[data-uuid='help:list:tasks']", wait: 15
    assert_selector "[data-hilfe-schluessel='#{FELD}'].hilfe-gezeigt", wait: 10
  end

  test "#2547: in einem Textfeld ist H ein Buchstabe" do
    mit_hilfe
    page.execute_script(<<~JS)
      const feld = document.createElement('input');
      feld.id = 'testfeld';
      document.body.appendChild(feld);
    JS
    taste("h", ziel: "document.getElementById('testfeld')")
    assert_no_selector "[data-hilfe-modus-hinweis]", wait: 0
    assert_empty leuchtend
  end
end
