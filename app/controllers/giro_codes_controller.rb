# #625 (Hans, 2026-06-14): Überweisungs-Formular. Kontakt (Empfänger) +
# Betrag + Verwendungszweck → live ein GiroCode (EPC069-12), den jede
# deutsche Banking-App scannen kann. Aufruf v.a. aus dem Personen-/Org-Blade
# (Banknote-Icon, ?contact_uuid=…); die IBAN lässt sich dabei direkt am
# Kontakt hinterlegen. Capability-Gate auf KnowledgeItem (read fürs Anzeigen,
# update fürs IBAN-Hinterlegen) statt einer eigenen Ressource.
class GiroCodesController < ApplicationController
  def show
    # #1850 (aus immoOS #1491): Wer eine Bankverbindung hat, steht zur Wahl —
    # nicht mehr, wer eine Kennung namens „IBAN" trägt.
    iban_uuids = BankAccount.where.not(iban: [ nil, "" ]).select(:knowledge_item_uuid)
    @contacts = KnowledgeItem.persons_and_orgs
                             .where(uuid: iban_uuids)
                             .order(:title)

    @contact_uuid = params[:contact_uuid].presence
    @amount       = params[:amount].presence
    @purpose      = params[:purpose].presence

    return if @contact_uuid.blank?

    @contact = KnowledgeItem.find_by(uuid: @contact_uuid)
    unless @contact
      @giro_error = "Kontakt nicht gefunden."
      return
    end

    # #1850 (aus immoOS #1491): Gelesen wird die Bankverbindung, nicht mehr
    # eine Kennung namens „IBAN". Der BIC kommt aus DERSELBEN Verbindung —
    # zwei getrennte Kennungen konnten auseinanderlaufen.
    konto        = @contact.bank_accounts.ordered.find { |b| b.iban.present? }
    @name        = @contact.title
    @stored_iban = konto&.iban
    @stored_bic  = konto&.bic
    # Im Feld hat der getippte Wert (params) Vorrang vor dem hinterlegten.
    @iban = params[:iban].presence || @stored_iban
    @bic  = params[:bic].presence  || @stored_bic
    # „IBAN hinterlegen" anbieten, sobald der getippte Wert noch nicht
    # (genau so) am Kontakt gespeichert ist.
    @can_save_iban = @iban.present? && norm_iban(@iban) != norm_iban(@stored_iban)

    return if @iban.blank? # noch keine IBAN → nur das Eingabefeld zeigen

    # #1171 (aus immoOS #1170): komma-bewusst — tr+to_f machte aus
    # „1.234,56" einen Zahl-QR-Code über 1,23 €.
    amt = Dezimalbetrag.parse(@amount).to_f
    begin
      @svg = GiroCode.svg(
        name:       @name,
        iban:       @iban,
        bic:        @bic,
        amount:     (amt.positive? ? amt : nil),
        remittance: @purpose,
        module_size: 6
      )
    rescue GiroCode::Error => e
      @giro_error = e.message
    end
  end

  # #625 (Hans): IBAN (und ggf. BIC) direkt aus dem Formular am Kontakt
  # hinterlegen. POST → Capability update.
  #
  # #1850 (aus immoOS #1491): als Bankverbindung, nicht mehr als Kennungen
  # „IBAN"/„BIC". Diese Stelle war genau der Weg, über den IBANs trotz zweier
  # Aufräumrunden immer wieder unter den Kennungen landeten.
  # #2295 (Testaudit): (1) nur an sichtbaren, schreibbaren Kontakten (vorher
  # `find_by` ohne Prüfung). (2) #1850 wollte keine Dubletten: Die EINE
  # Verbindung eines Kontakts wird weiter aktualisiert — aber ohne den alten
  # BIC an der neuen IBAN zu lassen. Geschützt ist, was woanders gebraucht
  # wird: das Konto eines Ausstellers (Zahlungsblock, GiroCode, ZUGFeRD) und
  # ein Mandatskonto (Document#debtor_bank_account) — dort kommt eine neue
  # IBAN als neue Verbindung dazu.
  def save_iban
    contact = find_visible!(KnowledgeItem, params[:contact_uuid], write: true)
    iban    = norm_iban(params[:iban])
    if iban.present?
      bic   = norm_iban(params[:bic]).presence
      konto = contact.bank_accounts.find { |b| b.iban == iban }
      if konto
        konto.update!(bic: bic) if bic
      elsif (frei = contact.bank_accounts.ordered.find { |b| iban_aenderbar?(contact, b) })
        frei.update!(iban: iban, bic: bic)
      else
        contact.bank_accounts.create!(iban: iban, bic: bic,
                                      position: (contact.bank_accounts.map(&:position).compact.max || 0) + 1)
      end
    end
    redirect_to giro_code_path(contact_uuid: params[:contact_uuid],
                               amount: params[:amount], purpose: params[:purpose])
  end

  private

  def norm_iban(v)
    v.to_s.gsub(/\s+/, "").upcase
  end

  # Tool arbeitet nur auf Kontakt-KIs — auf die KnowledgeItem-Capability
  # mappen (read fürs Anzeigen, update fürs save_iban) statt eine eigene
  # Ressource zu registrieren (sonst fail-closed 403, #564).
  # #2295: Eine Verbindung darf nur dann auf eine andere IBAN umgeschrieben
  # werden, wenn nichts an ihr hängt.
  def iban_aenderbar?(contact, konto)
    !contact.issuer? && !Document.exists?(debtor_bank_account_id: konto.id)
  end

  def controller_resource_type = "KnowledgeItem"
end
