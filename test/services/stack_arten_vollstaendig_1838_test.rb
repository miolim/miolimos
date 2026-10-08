require "test_helper"

# #1838: Die Card-Arten des Stapels stehen an ZWEI Orten — in der
# JS-Routingtabelle (`lib/blade_stack_routes.js`, zuständig für Klick und
# Zurück-Schritt) und in `BladeStackLoader::PREFIXES` (zuständig für das
# Neuladen der Seite). Beide müssen dieselben Arten kennen.
#
# Taten sie nicht: `time:` stand in KEINER der beiden Tabellen, sondern nur als
# handgeschriebene Adresse im Öffner-Mixin. Die Zeitbuchungs-Card trug damit
# eine Kennung, die beim Neuladen still verworfen und beim Zurückspringen zu
# `/knowledge_items/time:<id>/card` wurde. `bankledger:` kannte nur die
# JS-Seite. Dieser Test hält beide Seiten zusammen.
class StackArtenVollstaendig1838Test < ActiveSupport::TestCase
  ROUTES_JS = Rails.root.join("app/javascript/lib/blade_stack_routes.js")

  # Arten, die bewusst NUR im Browser aufgelöst werden. Jede Zeile braucht
  # einen Grund — sonst ist sie eine vergessene Art, kein Sonderfall.
  NUR_IM_BROWSER = {
    # Die PDF-Card hat keinen Datensatz: ihre Kennung ist base64url("<pfad>\n<titel>").
    # Serverseitig wiederherstellbar zu machen hieße, den Pfad beim Neuladen
    # erneut zu prüfen — eigene Aufgabe, siehe Kommentar auf #1838.
    "pdfcard:" => "kein Datensatz, Kennung ist base64url(Pfad+Titel)",
    # Die Eigenschaften-Card eines Themas hat kein eigenes Partial unter
    # BladeStackLoader::PARTIALS — sie wird nur über den Card-Endpunkt gerendert.
    "topicprops:" => "kein Loader-Partial, nur über /topics/:slug/properties_card"
  }.freeze

  # Zusammengesetzte Präfixe löst der Loader nicht über PREFIXES auf, sondern
  # per `start_with?` weiter oben in #parse — sie sind abgedeckt, heißen dort
  # aber anders.
  ZUSAMMENGESETZT = %w[list:topic: list:tag: list:search: refs:ki: refs:topic: render:topic:].freeze

  def js_praefixe
    ROUTES_JS.read.scan(/prefix:\s*"([^"]*)"/).flatten.reject(&:empty?)
  end

  test "jede Card-Art der JS-Tabelle kennt auch der Server" do
    unbekannt = js_praefixe.reject do |praefix|
      next true if ZUSAMMENGESETZT.include?(praefix)
      next true if NUR_IM_BROWSER.key?(praefix)
      BladeStackLoader::PREFIXES.key?(praefix.chomp(":"))
    end

    assert_empty unbekannt,
      "Diese Card-Arten kennt die JS-Tabelle, der Server aber nicht — sie " \
      "überleben kein Neuladen: #{unbekannt.join(', ')}. Entweder in " \
      "BladeStackLoader::PREFIXES eintragen oder hier mit Grund als " \
      "NUR_IM_BROWSER vermerken."
  end

  test "jede Art, die der Server kennt, hat ein Partial" do
    ohne_partial = BladeStackLoader::PREFIXES.values.uniq.reject do |kind|
      kind == :list || BladeStackLoader::Item::PARTIALS.key?(kind)
    end
    assert_empty ohne_partial, "Arten ohne Partial würden beim Rendern krachen: #{ohne_partial}"
  end

  test "die Ausnahmeliste enthält nur Arten, die es wirklich gibt" do
    veraltet = NUR_IM_BROWSER.keys - js_praefixe
    assert_empty veraltet,
      "Diese Ausnahmen zeigen auf Card-Arten, die es nicht mehr gibt: #{veraltet.join(', ')}"
  end

  # Der eigentliche Fehler, der #1838 ausgelöst hat — als Verhaltenstest.
  test "eine Zeitbuchungs-Card überlebt das Neuladen" do
    actor = HumanActor.create!(name: "Zeit", email: "z-#{SecureRandom.hex(3)}@t.local",
                              password: "secretsecret", role: :admin)
    Current.actor = actor
    topic = Topic.create!(name: "Zeitthema", slug: "zeitthema-#{SecureRandom.hex(3)}",
                          creator: actor)
    eintrag = TimeEntry.create!(topic: topic, actor: actor,
                                started_at: 2.hours.ago, ended_at: 1.hour.ago)

    items = BladeStackLoader.parse("time:#{eintrag.id}")

    assert_equal 1, items.size, "die Card fiel beim Neuladen still raus"
    assert_equal :time_entry, items.first.kind
    assert_equal "time:#{eintrag.id}", items.first.stack_uuid
    assert_equal({ entry: eintrag }, items.first.partial_locals)
  ensure
    Current.actor = nil
  end
end
