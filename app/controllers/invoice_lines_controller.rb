# #541 (Hans, 2026-06-09): Rechnungsposition als eigenes Detail-Blade. Position
# und Zeiten sind getrennt — hier werden die Positionsfelder bearbeitet und
# Zeitbuchungen zugeordnet/gelöst. Sind Zeiten zugeordnet, ist die Menge die
# Summe ihrer Stunden (sonst frei wählbar). Seit #926 gehört die Position
# zur Invoice-Entität.
class InvoiceLinesController < ApplicationController
  before_action :set_line

  # Detail-Blade der Position.
  stack_card :line, partial: "invoices/invoice_line_blade_card"

  # Felder bearbeiten (Beschreibung/Preis/USt; Menge nur ohne zugeordnete Zeiten).
  def update_line
    return reject_locked if @line.invoice.locked?
    attrs = {}
    attrs[:description] = params[:description]            if params.key?(:description)
    attrs[:unit_price]  = decimal(params[:unit_price])   if params.key?(:unit_price)
    attrs[:tax_rate]    = decimal(params[:tax_rate], 19) if params.key?(:tax_rate)
    if params.key?(:quantity) && !@line.time_based?
      attrs[:quantity] = decimal(params[:quantity])
      attrs[:unit]     = params[:unit].to_s.strip if params.key?(:unit)
    end
    @line.update!(attrs) if attrs.any?
    @line.invoice.reload.zahlungspflichten_nachziehen!   # #2295
    render_card
  end

  # Abrechenbare Zeitbuchung(en) dieser Position zuordnen — einzeln oder ganze
  # Item-Gruppe (time_entry_ids[]). #541 (Hans, 2026-06-09).
  # #1700 (Hans): „Im Moment kann man eine Rechnungsposition nicht löschen.
  # Das kann auch über die Detail-Card passieren." Zugeordnete Zeiten werden
  # frei (dependent: :nullify), nicht gelöscht. Die Card verschwindet aus dem
  # Stapel, die Positionsliste der Rechnung zeigt die neuen Summen.
  def destroy_line
    return reject_locked if @line.invoice.locked?

    invoice = @line.invoice
    @line.destroy!
    invoice.reload.zahlungspflichten_nachziehen!   # #2295
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.remove("stack_card_invoiceline:#{@line.id}"),
          turbo_stream.replace("invoice_invoice_lines_#{invoice.id}",
            partial: "invoices/invoice_lines", locals: { invoice: invoice })
        ]
      end
      format.html { redirect_to invoices_path(stack: "list:invoices,invoice:#{invoice.id}"), status: :see_other }
    end
  end

  def assign_time
    return reject_locked if @line.invoice.locked?
    return head(:unprocessable_content) if @line.invoice.eingehend?  # #968: keine Zeiten an fremden Belegen
    ids = Array(params[:time_entry_ids]).presence || [params[:time_entry_id]].compact
    TimeEntry.where(id: ids, invoice_line_id: nil, billable: true, status: "finished")
             .update_all(invoice_line_id: @line.id)
    @line.recompute_quantity_from_times!
    render_card
  end

  # Eine zugeordnete Zeitbuchung wieder lösen (wird wieder abrechenbar).
  def unassign_time
    return reject_locked if @line.invoice.locked?
    te = @line.time_entries.find_by(id: params[:time_entry_id])
    if te
      te.update!(invoice_line: nil)
      @line.recompute_quantity_from_times!
    end
    render_card
  end

  private

  # #541: weicher Gate wie InvoicesController — Zugriff über die (vorhandene)
  # Task-Capability.
  def controller_resource_type = "Task"

  # #2295 (Testaudit): Die Position wird über ihre RECHNUNG geprüft — sichtbar
  # (sonst 404) und schreibbar (sonst 403). Vorher `InvoiceLine.find` ohne
  # jede Prüfung: Ein Mitglied ohne Sicht auf die Rechnung konnte Positionen
  # löschen (gemessen: 303, Position weg), die Zeiten wurden wieder abrechenbar.
  def set_line
    @line = InvoiceLine.find(params[:id])
    ensure_visible!(@line.invoice, Invoice)
  end

  # Position-Blade + (falls im DOM) die Positionsliste der Rechnung ersetzen,
  # damit die Summen sofort stimmen.
  def render_card
    @line.reload
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace("stack_card_invoiceline:#{@line.id}",
            partial: "invoices/invoice_line_blade_card", locals: { line: @line }),
          turbo_stream.replace("invoice_invoice_lines_#{@line.invoice_id}",
            partial: "invoices/invoice_lines", locals: { invoice: @line.invoice })
        ]
      end
      format.html { redirect_to invoices_path(stack: "list:invoices,invoice:#{@line.invoice_id}"), status: :see_other }
    end
  end

  def reject_locked
    respond_to do |format|
      format.html { redirect_to invoices_path, alert: "Rechnung ist final (gesperrt).", status: :see_other }
      format.any  { head :forbidden }
    end
  end

  # #1171 (aus immoOS #1170): komma-bewusst — das naive tr(",", ".") machte
  # aus „1.234,56" per ArgumentError-Rescue still den Default 0.
  def decimal(raw, default = 0)
    Dezimalbetrag.parse(raw) || BigDecimal(default.to_s)
  end
end
