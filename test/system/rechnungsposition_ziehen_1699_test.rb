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
  end

  def reihenfolge
    all("#invoice_invoice_lines_#{@invoice.id} [data-line-id] input[name='description']").map(&:value)
  end

  test "die dritte Position laesst sich am Griff nach oben ziehen" do
    page.driver.resize_window(1600, 900)
    visit "/invoices?stack=list:invoices,invoice:#{@invoice.id}"
    assert_selector "#invoice_invoice_lines_#{@invoice.id} [data-line-id]", count: 3, wait: 15
    assert_equal %w[Alpha Beta Gamma], reihenfolge

    # Sortable.js (forceFallback) hört auf Maus-Ereignisse, nicht auf das
    # HTML5-Drag von drag_to — also die Maus selbst führen: drücken, in
    # Schritten nach oben, loslassen.
    mitte = ->(i) {
      page.evaluate_script(<<~JS)
        (() => { const r = document.querySelectorAll("#invoice_invoice_lines_#{@invoice.id} [data-ui-icon='position_greifen']")[#{i}].getBoundingClientRect();
                 return [r.left + r.width / 2, r.top + r.height / 2] })()
      JS
    }
    von, nach = mitte.(2), mitte.(0)
    maus = page.driver.browser.mouse
    maus.move(x: von[0], y: von[1]).down
    8.times { |k| maus.move(x: von[0], y: von[1] + (nach[1] - von[1] - 4) * (k + 1) / 8.0); sleep 0.05 }
    maus.up

    assert_equal %w[Gamma Alpha Beta], reihenfolge, "im Browser steht Gamma oben"
    # Der Server hat es übernommen.
    assert_equal %w[Gamma Alpha Beta], @invoice.invoice_lines.ordered.map(&:description)
  end
end
