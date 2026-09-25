require "application_system_test_case"

# immoOS #1716 (Hans): „Wenn die Hilfe Card geöffnet ist, bekommen alle Marker,
# die in der Hilfe-Card erwähnt werden, einen leichten blauen
# Hintergrundschatten, wenn ich die UMSCHALT-Taste gedrückt halte. Dann kann ich
# diese Marker auf der Inhalts-Card anklicken und sie werden auf der Hilfe-Card
# entsprechend in den Fokus gescrollt und gehighlighted."
#
# Die Tasten kommen als DOM-Ereignisse — gemessen wird, was Hans sieht: der
# Schein auf der Grundstücks-Card und die Hervorhebung in der Hilfe.
class HilfeRueckweg1716Test < ApplicationSystemTestCase
  setup do
    @hans = create_human(name: "Hans Groth")
    %w[Property Building Unit KnowledgeItem HelpCard Task].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    @property = Property.create!(label: "Ahornallee 1")
    HelpCard.create!(key: "property.details",
                     user_body: "Erst :feld:real_estate.fields.label:, dann nochmal :feld:real_estate.fields.label:.")
    login_as(@hans)
    visit "/properties?stack=property:#{@property.id},help:property.details"
    assert_selector "[data-hilfe-schluessel='real_estate.fields.label']", count: 2, wait: 20
  end

  def taste(art)
    page.execute_script("document.dispatchEvent(new KeyboardEvent('#{art}', { key: 'Shift', shiftKey: #{art == 'keydown'}, bubbles: true }))")
  end

  def leuchtend
    page.evaluate_script("[...document.querySelectorAll('.hilfe-rueckweg')].map((el) => el.dataset.i18nKey)")
  end

  # Umschalt+Klick auf das leuchtende Ziel; liefert, ob ein anderer Handler den Klick noch sah.
  def umschalt_klick
    page.evaluate_script(<<~JS)
      (() => {
        const ziel = document.querySelector('.hilfe-rueckweg');
        let durch = false;
        const spion = () => { durch = true };
        ziel.addEventListener('click', spion);
        ziel.dispatchEvent(new MouseEvent('click', { shiftKey: true, bubbles: true, cancelable: true, button: 0 }));
        ziel.removeEventListener('click', spion);
        return durch;
      })()
    JS
  end

  def gezeigte_stelle
    page.evaluate_script(<<~JS)
      (() => {
        const alle = [...document.querySelectorAll("[data-hilfe-schluessel='real_estate.fields.label']")];
        return alle.findIndex((el) => el.classList.contains('hilfe-gezeigt'));
      })()
    JS
  end

  test "#1716: Umschalt lässt die erwähnte Stelle leuchten, Loslassen löscht es" do
    assert_empty leuchtend, "ohne Umschalt leuchtet nichts"

    taste("keydown")
    assert_equal ["real_estate.fields.label"], leuchtend,
                 "die Beschriftung auf der Grundstücks-Card muss leuchten — einmal, auch bei zwei Erwähnungen"

    taste("keyup")
    assert_empty leuchtend
  end

  test "#1716: Umschalt+Klick springt in die Hilfe, der nächste Klick zur nächsten Erwähnung" do
    taste("keydown")

    refute umschalt_klick, "der Klick gehört der Hilfe — das Öffnen-Menü darf ihn nicht mehr sehen"
    assert_equal 0, gezeigte_stelle, "erste Erwähnung hervorgehoben"

    umschalt_klick
    assert_equal 1, gezeigte_stelle, "zweiter Klick: zweite Erwähnung"

    umschalt_klick
    assert_equal 0, gezeigte_stelle, "und wieder von vorn"
  end

  test "#1716: beim Tippen ist Umschalt die Großschreibung" do
    page.execute_script(<<~JS)
      const feld = document.createElement('input');
      document.body.appendChild(feld);
      feld.dispatchEvent(new KeyboardEvent('keydown', { key: 'Shift', shiftKey: true, bubbles: true }));
    JS
    assert_empty leuchtend
  end
end
