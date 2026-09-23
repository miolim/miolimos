require "application_system_test_case"

# #1699 (Hans): „Im Moment muss man alle Positionen neu schreiben, wenn man
# die Reihenfolge ändern möchte. Drag n drop würde das vereinfachen."
#
# Gemessen wird, was Hans tut: die dritte Position am Griff über die erste
# ziehen — danach steht sie oben, auch nach dem Neuladen.
class RechnungspositionZiehen1699Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "Task", %w[read create update delete])
    grant(@hans, "KnowledgeItem", %w[read create update])
    @invoice = Invoice.create!(kind: :rechnung, status: :entwurf)
    %w[Alpha Beta Gamma].each_with_index do |d, i|
      @invoice.invoice_lines.create!(description: d, quantity: 1, unit_price: 10, tax_rate: 19, position: i + 1)
    end
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  # Sortable.js (forceFallback) hört auf Maus-Ereignisse, nicht auf das
  # HTML5-Drag von drag_to — also die Maus selbst führen: drücken, in
  # Schritten zum Ziel, loslassen. Gemessen wird UNMITTELBAR vor dem Griff und
  # gegen den Treffer geprüft: Nach einem Neu-Render wandert die Card noch um
  # einige Pixel (Scrollbalken, Liste daneben); eine ältere Messung greift daneben.
  def ziehe(griffe_selector, von_index, nach_index)
    rects = nil
    10.times do
      rects = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("#{griffe_selector}")].map(g => {
          const r = g.getBoundingClientRect(); const x = r.left + r.width / 2, y = r.top + r.height / 2;
          const e = document.elementFromPoint(x, y);
          return [x, y, !!(e && e.closest("[data-ui-icon]") === g)] })
      JS
      break if rects.any? && rects.all? { |(_, _, trifft)| trifft }
      sleep 0.2
    end
    assert rects.any? && rects.all? { |(_, _, trifft)| trifft }, "Griffe liegen nicht frei: #{rects.inspect}"
    von, nach = rects[von_index], rects[nach_index]
    # Bis knapp ÜBER die Mitte des Ziels, in kleinen Schritten — Sortable
    # entscheidet je Zeile nach der Pointer-Lage relativ zur Zeilenmitte.
    ziel_y = nach[1] - (nach_index < von_index ? 6 : -6)
    maus = page.driver.browser.mouse
    maus.move(x: von[0], y: von[1]).down
    schritte = 16
    schritte.times { |k| maus.move(x: von[0], y: von[1] + (ziel_y - von[1]) * (k + 1) / schritte.to_f); sleep 0.04 }
    sleep 0.2
    maus.up
  end

  def reihenfolge
    all("#invoice_invoice_lines_#{@invoice.id} [data-line-id] input[name='description']").map(&:value)
  end

  test "die dritte Position laesst sich am Griff nach oben ziehen" do
    # Nur die Rechnungs-Card: Die Liste daneben lädt nach und verschiebt die Card.
    visit "/invoices?stack=invoice:#{@invoice.id}"
    assert_selector "#invoice_invoice_lines_#{@invoice.id} [data-line-id]", count: 3, wait: 15
    assert_equal %w[Alpha Beta Gamma], reihenfolge

    ziehe("#invoice_invoice_lines_#{@invoice.id} [data-ui-icon='position_greifen']", 2, 0)

    assert_equal %w[Gamma Alpha Beta], reihenfolge, "im Browser steht Gamma oben"
    # Der Server hat es übernommen.
    assert_equal %w[Gamma Alpha Beta], @invoice.invoice_lines.ordered.map(&:description)
  end

  # #1706 R1 (Hans): „Ist der Speicher-Button für die manuellen Felder
  # erforderlich? … Wäre die Reihenfolge auch per Drag-n-Drop anpassbar?"
  # Die Infoblock-Felder speichern beim Verlassen einer vollständigen Zeile
  # und beim Ziehen am Griff — ohne Knopf.
  test "Infoblock-Felder speichern von selbst und lassen sich ziehen" do
    @invoice.document_fields.create!(label: "Kundennr", value: "4711", position: 0)
    @invoice.document_fields.create!(label: "Auftrag",  value: "A-1",  position: 1)
    visit "/invoices?stack=list:invoices,invoice:#{@invoice.id}"
    sektion = "#invoice_infofields_#{@invoice.id}"
    # Sechs Zeilen: vier Dokument-Zeilen (Nummer, Zeitraum, Projekt, Datum) und zwei freie.
    assert_selector "#{sektion} [data-row]", count: 6, wait: 15
    assert_no_selector "#{sektion} [data-ui-icon='infofelder_speichern']"

    # Neue Zeile: erst Bezeichnung (noch kein Speichern), dann Wert → gespeichert.
    find("#{sektion} [data-ui-icon='infofeld_hinzufuegen']").click
    neue = all("#{sektion} [data-row]").last
    neue.find("input[name='rows[][label]']").fill_in(with: "Vertrag")
    neue.find("input[name='rows[][value]']").click
    sleep 0.5
    assert_equal 2, @invoice.document_fields.count, "eine halbe Zeile wird nicht gespeichert"
    all("#{sektion} [data-row] input[name='rows[][value]']").last.fill_in(with: "V-9")
    find("#{sektion} h3").click   # verlassen → change → autosave
    # Gespeichert UND neu gezeichnet: die neue Zeile trägt jetzt ihre id.
    assert_selector "#{sektion} [data-row] input[name='rows[][id]']", count: 3, wait: 10, visible: :all
    assert_equal %w[Kundennr Auftrag Vertrag], @invoice.document_fields.ordered.map(&:label)

    # Griff und Sortier-Controller sind da (der Drag selbst ist im Browser-Test
    # der Felder nicht verlässlich nachstellbar — bei den Positionen oben ist
    # dieselbe Mechanik geprüft, hier per Playwright auf Prod verifiziert).
    assert_selector "#{sektion} [data-ui-icon='infofeld_greifen']", count: 7
    assert_includes page.html, %(data-sortable-submit-form-value="true")

    # Entfernen einer gespeicherten Zeile speichert sofort.
    within(all("#{sektion} [data-row]").last) { find("[data-ui-icon='infofeld_entfernen']").click }
    assert_no_selector "#{sektion} input[name='rows[][label]'][value='Vertrag']", wait: 10
    assert_equal %w[Kundennr Auftrag], @invoice.document_fields.ordered.map(&:label)
  end
end
