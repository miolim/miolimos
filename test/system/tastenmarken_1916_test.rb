require "application_system_test_case"

# #1916 (Hans): „Durch Tippen der Taste fokussiert die entsprechende Card."
#
# Hier läuft der echte Weg: Marke am Rücken, Tastendruck, Fokus. Die Zuordnung
# Tastenlage ↔ Position ist in test/javascript/stack_tastenmarken.test.js ohne
# Browser geprüft — dieser Test prüft, dass sie im Stapel ankommt.
class Tastenmarken1916Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    grant(@hans, "Topic", %w[read])
    grant(@hans, "Task", %w[read])

    @tmp_base = Pathname.new(Dir.mktmpdir("miolim-1916-"))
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

  def stapel_oeffnen
    visit "/dashboard?stack=#{@items.map(&:uuid).join(',')}"
    assert_selector "#blade_stack_container .stack-card[data-uuid]", count: 3
    sleep 0.8
  end

  # Leerstring statt null fuer „keine Marke": Cuprite liefert ein Array aus
  # lauter null als leeres Array zurueck, und dann sagt der Test nichts mehr.
  def marken
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('#blade_stack_container .stack-card'))
           .map(k => { const m = k.querySelector('[data-blade-tastenmarke]'); return m ? m.textContent : '-' })
    JS
  end

  def aktiver_index
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('#blade_stack_container .stack-card'))
           .findIndex(k => k.dataset.active === 'true')
    JS
  end

  def taste(code)
    # Die Lage der Taste zählt, nicht ihr Zeichen — deshalb `code` setzen.
    page.execute_script(<<~JS)
      document.dispatchEvent(new KeyboardEvent('keydown',
        { key: 'x', code: '#{code}', bubbles: true }))
    JS
    sleep 0.6
  end

  test "die Raecken tragen die Marken der Reihe nach" do
    stapel_oeffnen
    assert_equal %w[1 2 3], marken
  end

  test "eine Taste fokussiert die Card an ihrer Stelle" do
    stapel_oeffnen
    assert_equal 2, aktiver_index, "zuletzt geöffnete Card ist aktiv"

    taste("Digit1")
    assert_equal 0, aktiver_index

    taste("Digit3")
    assert_equal 2, aktiver_index
  end

  # Der Grund für `code` statt `key`: Dieselbe Lage trägt je Layout ein anderes
  # Zeichen. Hier kommt ein unsinniges `key` mit — es darf nicht zählen.
  test "erkannt wird die Lage der Taste, nicht das Zeichen" do
    stapel_oeffnen
    taste("Digit2")
    assert_equal 1, aktiver_index, "Digit2 zählt, obwohl das Zeichen 'x' hieß"
  end

  test "eine Taste ohne Card dahinter aendert nichts" do
    stapel_oeffnen
    taste("Digit1")
    assert_equal 0, aktiver_index
    taste("Digit9")
    assert_equal 0, aktiver_index, "neun Karten gibt es nicht — der Fokus bleibt"
  end

  # Sonst springt der Fokus, während man eine Notiz schreibt.
  test "in einem Eingabefeld bleiben die Tasten stumm" do
    stapel_oeffnen
    taste("Digit3")
    assert_equal 2, aktiver_index
    page.execute_script(<<~JS)
      const feld = document.createElement('input');
      feld.id = 'probefeld';
      document.body.appendChild(feld);
      feld.focus();
      feld.dispatchEvent(new KeyboardEvent('keydown',
        { key: '1', code: 'Digit1', bubbles: true }));
    JS
    sleep 0.5
    assert_equal 2, aktiver_index, "im Textfeld darf die Taste nichts tun"
  end

  test "abgeschaltet gibt es keine Marken und keine Tastenwirkung" do
    @hans.update_preferences("stack_tastenmarken" => false)
    stapel_oeffnen
    assert_equal %w[- - -], marken
    taste("Digit1")
    assert_equal 2, aktiver_index, "ohne die Einstellung bleibt der Fokus"
  end
end
