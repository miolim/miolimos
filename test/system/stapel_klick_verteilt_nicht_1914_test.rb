require "application_system_test_case"

# #1914 (Hans über schuliq #1912): „Bei einem Klick auf einen Schalter auf der
# Szenario-Card wird immer die Card maximiert … Stattdessen soll sich die
# Stack-Ansicht dadurch nicht verändern."
#
# Seit #1851 R4/R5 hängt die Breiten-Verteilung am Fokus. Ein Klick IN eine
# Card setzte sie aktiv — und das nächste Neu-Layout aus beliebigem Grund
# rechnete mit diesem Fokus und verschob den Stapel, obwohl niemand navigiert
# hatte. Seit #1914 sind „angeklickt" und „darf den Platz beanspruchen" zwei
# verschiedene Dinge.
class StapelKlickVerteiltNicht1914Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    grant(@hans, "Topic", %w[read])
    grant(@hans, "Task", %w[read])
    # Kartenart „Wissen" nimmt den freien Platz (#1851).
    @hans.update_preferences("card_full_width" => [ "ki" ], "card_widths" => { "ki" => 30 })

    # Dateien wie in blade_stack_test.rb: KIs brauchen einen file_path, und
    # der Stapel rendert den Rumpf aus der Datenbank (#564).
    @tmp_base = Pathname.new(Dir.mktmpdir("miolim-1914-"))
    @original_base = FileProxy::BASE_PATH
    FileProxy.send(:remove_const, :BASE_PATH)
    FileProxy.const_set(:BASE_PATH, @tmp_base)
    FileUtils.mkdir_p(@tmp_base.join("knowledge/notes"))

    @items = %w[alpha beta gamma].map do |name|
      rel = "knowledge/notes/#{name}.md"
      File.write(@tmp_base.join(rel), "# #{name.capitalize}\n\nInhalt von #{name}.\n")
      KnowledgeItem.create!(uuid: SecureRandom.uuid, title: name.capitalize,
                            item_type: "note", creator: @hans, file_path: rel,
                            body: "Inhalt von #{name}.", content_hash: "h-#{name}")
    end
    login_as(@hans)
  end

  teardown do
    if @original_base
      FileProxy.send(:remove_const, :BASE_PATH)
      FileProxy.const_set(:BASE_PATH, @original_base)
    end
    FileUtils.remove_entry(@tmp_base) if @tmp_base&.exist?
  end

  def breiten
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('#blade_stack_container .stack-card[data-uuid]'))
           .map(k => Math.round(k.getBoundingClientRect().width))
    JS
  end

  def stapel_oeffnen
    visit "/dashboard?stack=#{@items.map(&:uuid).join(',')}"
    assert_selector "#blade_stack_container .stack-card[data-uuid]", count: 3
    # Warten, bis die Verteilung einmal gelaufen ist: eine Card ist breiter
    # als die eingestellten 30rem (480 px).
    assert_operator breiten.max, :>, 480
  end

  test "ein Klick in eine Card und ein spaeteres Neu-Layout lassen die Breiten in Ruhe" do
    stapel_oeffnen
    vorher = breiten

    # In die ERSTE Card klicken — ohne Fix beansprucht sie damit den Platz.
    first("#blade_stack_container .stack-card[data-uuid]").click
    # Genau das, was in Hans' Fall der nachladende Frame auslöste: ein
    # Neu-Layout aus beliebigem Grund.
    page.execute_script("window.dispatchEvent(new CustomEvent('blade-stack:relayout'))")
    sleep 0.6

    assert_equal vorher, breiten,
                 "ein Klick in den Inhalt darf den Stapel nicht umbauen"
  end

  # Nachtrag (gemeldet von schuliq_builder): In seiner Konstellation wird die
  # Card mit dem Platzanspruch nach jeder Wahl aufgefrischt. refreshCard
  # ersetzt dabei das Element — der gemerkte Anspruch zeigte danach auf einen
  # Knoten, der nicht mehr im Stapel hing, und der Rückfall auf „die
  # angeklickte Card" machte den Fehler wieder auf.
  test "ein Auffrischen der Card mit dem Platzanspruch laesst die Breiten in Ruhe" do
    stapel_oeffnen
    vorher = breiten
    uuid = @items.last.uuid

    # In die ERSTE Card klicken (verschiebt den Anspruch nicht) …
    first("#blade_stack_container .stack-card[data-uuid]").click
    sleep 0.3
    # … und dann die Card auffrischen, die den Anspruch hat.
    page.execute_script(<<~JS)
      const el = document.querySelector('[data-controller~="blade-stack"]');
      const ctl = window.Stimulus.getControllerForElementAndIdentifier(el, 'blade-stack');
      ctl.refreshCard('#{uuid}');
    JS
    sleep 1.2
    page.execute_script("window.dispatchEvent(new CustomEvent('blade-stack:relayout'))")
    sleep 0.6

    assert_equal vorher, breiten,
                 "nach dem Auffrischen muss der Platzanspruch bei derselben Card liegen"
  end

  # Die Gegenprobe: Ein BEWUSSTER Fokuswechsel verteilt weiter neu — sonst
  # hätte ich #1851 mit diesem Fix wieder ausgehebelt.
  test "ein Fokuswechsel per Tastatur verteilt weiter neu" do
    stapel_oeffnen
    vorher = breiten

    # Cmd/Ctrl+Alt+Links — derselbe Weg wie das Mausrad (moveActive).
    # Modifier-Tasten erreicht Cuprite nur über ein echtes Ereignis
    # (Muster aus hilfe_rueckweg_1716_test.rb).
    page.execute_script(<<~JS)
      document.dispatchEvent(new KeyboardEvent('keydown',
        { key: 'ArrowLeft', ctrlKey: true, altKey: true, bubbles: true }))
    JS
    sleep 0.8

    assert_not_equal vorher, breiten,
                     "beim Durchblättern soll die Breite dem Fokus folgen"
  end
end
