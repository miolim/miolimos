module DocumentsHelper
  # #786 Inkr.2: Ausfüll-Lücke im SEPA-Mandat (leeres Feld → handschriftlich
  # ausfüllbar). Inline-Linie mit Mindestbreite.
  def ls_blank
    '<span class="ls-fill"></span>'.html_safe
  end

  # #532 Phase 2 (Hans, 2026-06-07): Briefkopf-Absenderzeilen aus einem
  # Aussteller-KI (issuer). Zieht Name, Sitz (billing- bzw. erste Adresse),
  # E-Mail und USt-IdNr aus den Stammdaten. Liefert HTML mit <br>-Trennern
  # für den .doc-sender-Block. Ohne Aussteller: leer (Partial zeigt Platzhalter).
  # #1706 (Hans): „Bitte alle Felder, die im Brief/auf der Rechnung angezeigt
  # werden (können), auch auf der Card in den Infoblock-Feldern anzeigen."
  # R2: „Das Drag'n'drop sollte sich auf alle drei Typen von Feldern im
  # Infoblock beziehen … und die Reihenfolge sollte sich dann auch im PDF
  # wiederfinden. Die Infos, die am Kontakt hängen, sollten den Kontakt unten
  # nennen."
  #
  # EINE Quelle für den Infoblock: dieselbe, geordnete Zeilenliste speist den
  # Druck (din_page) und die Card. Drei Arten (`art`):
  #   :dokument — Nummer, Leistungszeitraum, Projekt, Datum (Schlüssel fest)
  #   :kontakt  — Kennungen aus den Stammdaten (identifier:<id>); die
  #               Steuerangaben des Ausstellers stehen von selbst an, alle
  #               anderen werden angekreuzt
  #   :feld     — freie Felder (field:<id>), inline editierbar
  # Reihenfolge: info_row_order (Schlüsselliste); Unbekanntes hängt sich in
  # der Standardreihenfolge an. Sichtbar: Dokument-/Steuer-Zeilen, solange
  # nicht in hidden_info_rows; übrige Kennungen, wenn in shown_identifier_ids.
  # `pflicht` = Pflichtangabe nach § 14 UStG einer Rechnung (Warnung, kein Verbot).
  InfoRow = Struct.new(:key, :art, :label, :value, :shown, :pflicht, :kontakt, :feld, :identifier, :steuer, keyword_init: true) do
    def printed? = shown && value.present?
    # Angekreuzt statt von selbst da: übrige Kennungen (opt-in).
    def optional_kennung? = art == :kontakt && !steuer
  end

  def info_block_rows(printable)
    hidden   = Array(printable.hidden_info_rows)
    shown_id = Array(printable.shown_identifier_ids)
    pflicht  = printable.is_a?(Invoice) && printable.rechnung?
    datum    = (l(printable.document_date, format: :long) if printable.document_date)
    projekt  = printable.topic&.name

    dokument = ->(key, label, value, pflicht: false) {
      InfoRow.new(key: key, art: :dokument, label: label, value: value, pflicht: pflicht, shown: !hidden.include?(key))
    }
    kontakt = ->(idr) {
      key    = "identifier:#{idr.id}"
      steuer = printable.steuer_kennung?(idr)
      wer    = [idr.knowledge_item&.title, (idr.counterparty&.title if idr.counterparty)].compact.join(" → ")
      InfoRow.new(key: key, art: :kontakt, label: idr.label, value: idr.value, identifier: idr, kontakt: wer,
                  steuer: steuer, pflicht: steuer && pflicht,
                  shown: steuer ? !hidden.include?(key) : shown_id.include?(idr.id))
    }
    felder = printable.document_fields.ordered.map do |f|
      InfoRow.new(key: "field:#{f.id}", art: :feld, label: f.label, value: f.value, feld: f, shown: true)
    end
    steuer, andere = printable.identifier_candidates.map(&kontakt).partition(&:steuer)

    standard =
      if printable.is_a?(Invoice)
        zeitraum = if printable.service_start
          "#{l(printable.service_start, format: :default)}#{"\u00A0– #{l(printable.service_end, format: :default)}" if printable.service_end}"
        end
        [
          dokument.("number", t("documents.render.invoice_number"), printable.number, pflicht: pflicht),
          *steuer,
          dokument.("service_period", t("documents.render.service_period"), zeitraum, pflicht: pflicht),
          dokument.("project", t("documents.render.project"), projekt),
          *felder, *andere,
          dokument.("date", t("documents.render.date"), datum, pflicht: pflicht)
        ]
      else
        [
          dokument.("date", t("documents.render.date"), datum),
          dokument.("project", t("documents.render.project"), projekt),
          *felder, *steuer, *andere
        ]
      end

    reihenfolge = Array(printable.info_row_order)
    standard.sort_by.with_index { |r, i| [reihenfolge.index(r.key) || (reihenfolge.size + i), i] }
  end

  # Die Zeilen, die gedruckt werden: sichtbar und mit Wert — bis auf das Datum,
  # das als Zeile immer steht (Konvention seit #532).
  def info_block_print_rows(printable)
    info_block_rows(printable).select { |r| r.printed? || (r.key == "date" && r.shown) }.map { |r| [r.label, r.value] }
  end

  def document_sender_html(issuer)
    return "".html_safe unless issuer

    email = issuer.contact_points.emails.ordered.first
    phone = issuer.contact_points.phones.ordered.first

    # #1693 (Hans): Im Briefkopf darf nicht zwischen Straße und Hausnummer oder
    # zwischen PLZ und Ort umgebrochen werden. Jede Adresszeile bleibt ein
    # Stück (nowrap); umgebrochen wird nur an den Trennpunkten.
    line1 = safe_join([issuer.title, *document_address_lines(issuer)].compact_blank
                        .map { |t| tag.span(t, class: "nobr") }, " · ")
    # #532: E-Mail + Telefon des Absenders in den Briefkopf.
    line2 = []
    line2 << email.value if email
    line2 << "Tel. #{phone.value}" if phone
    line3 = []
    line3 << "USt-IdNr. #{document_vat_id(issuer)}" if document_vat_id(issuer).present?

    lines = [line1, line2.join(" · "), line3.join(" · ")].reject(&:blank?)
    safe_join(lines.map { |l| l.html_safe? ? l : ERB::Util.html_escape(l) }, tag.br)
  end

  # #1168: Logo des Ausstellers als Data-URI einbetten — die Dokument-HTMLs
  # müssen selbst-enthalten sein (Headless-Chrome-PDF ohne Asset-Server,
  # siehe DocumentPdf). Liefert nil, wenn kein Logo hinterlegt ist oder die
  # Datei fehlt; der Briefkopf fällt dann auf den Ausstellernamen zurück.
  def document_logo_tag(issuer)
    logo = issuer&.logo
    return nil if logo&.file_path.blank?
    full = FileProxy::BASE_PATH.join(logo.file_path)
    return nil unless File.exist?(full)
    mime = Mime::Type.lookup_by_extension(File.extname(full).delete(".").downcase).to_s
    return nil unless mime.start_with?("image/")
    data = Base64.strict_encode64(File.binread(full))
    image_tag("data:#{mime};base64,#{data}", alt: issuer.title, class: "doc-logo-img")
  end

  # #532: Einzeilige Absenderangabe für die DIN-5008-Rücksendeangabe im
  # Anschriftfeld (Name · Straße · PLZ Ort). Ohne Aussteller: Platzhalter.
  def document_sender_oneline(issuer)
    return "Absender — Aussteller wählen" unless issuer
    [issuer.title, document_address_oneline(issuer)].compact_blank.join(" · ")
  end

  # #532: Empfänger-Adresszeilen fürs Anschriftfeld (Name + Adresse).
  # Strukturierte Postadresse (#532), Fallback auf alten Adress-ContactPoint.
  # #694: optionale override-Postadresse (pro Dokument gewählt) durchreichen.
  # #1090 Nachtrag: akademischer Titel vor dem Namen („Prof. Dr. Erika
  # Meier") — DIN 5008 führt den Titel in der Namenszeile.
  def document_recipient_lines(ki, override: nil)
    return ["Empfänger — kein KI gewählt"] unless ki
    name = [ki.academic_title.presence, ki.title].compact.join(" ")
    [name] + document_address_lines(ki, override: override)
  end

  # #1171 (aus immoOS #1069): Anschriftfeld eines Belegs — kann MEHRERE
  # Namenszeilen haben; eine hinterlegte Kurzform („Eheleute Mustermann")
  # ersetzt die Namenszeilen. Die Adresse kommt weiterhin vom `recipient` —
  # die gemeinsame Wohnung ist dieselbe, ein zweiter Adressblock wäre falsch.
  def printable_recipient_lines(printable)
    ki = printable.recipient
    return ["Empfänger — kein KI gewählt"] unless ki
    names = printable.recipient_name_lines.presence || [ki.title]
    names + document_address_lines(ki, override: printable.chosen_recipient_address)
  end

  # Strukturierte Adresszeilen eines KI (primäre Postadresse), Fallback auf
  # den alten Adress-ContactPoint (einzeilig).
  # #694: optionale override-Postadresse (pro Dokument gewählt) hat Vorrang.
  def document_address_lines(ki, override: nil)
    return [] unless ki
    # #622: ins DIN-Fenster gehört die VERSANDanschrift (Postadresse/
    # Postfach, falls markiert) — die Rechnungs-Stammdaten (EN16931)
    # nutzen weiterhin primary_address/billing.
    if override && !override.blank?
      override.lines
    elsif (a = ki.mailing_address) && !a.blank?
      a.lines
    else
      # #762 (Hans, 2026-06-23): der einzeilige address-ContactPoint-Fallback
      # ist entfernt — Adressen kommen jetzt strukturiert aus PostalAddress.
      []
    end
  end

  # #2702 (Hans, aus immoOS ffa1fb2d): „In der Unterschriftenzeile heißt es
  # ‚25704 Bargenstedt, den …' — Bitte die Postleitzahl weglassen." Ort = nur
  # die Stadt aus derselben Anschrift, die document_address_lines wählt (nicht
  # die letzte Zeile: die trägt die PLZ oder bei Auslandsanschriften das Land).
  def document_signing_place(ki)
    return nil unless ki
    a = ki.mailing_address
    a.city.presence if a && !a.blank?
  end

  def document_address_oneline(ki)
    document_address_lines(ki).join(" · ").presence
  end

  # #625 (Hans): GiroCode-SVG für eine ausgehende Rechnung (#926: Invoice-
  # Entität) — Empfänger = der Aussteller (= wir), Betrag = Bruttosumme,
  # Zweck = Rechnungsnummer. nil ohne Aussteller-IBAN oder bei Betrag 0.
  def document_giro_code_svg(invoice, module_size: 3)
    return nil unless invoice.issuer_iban.present?
    return nil unless invoice.gross_total.to_f.positive?
    ref = invoice.number.present? ? "Rechnung #{invoice.number}" : "Rechnung ##{invoice.id}"
    GiroCode.svg(
      name:       invoice.issuer&.title,
      iban:       invoice.issuer_iban,
      bic:        invoice.issuer_bic,
      amount:     invoice.gross_total,
      remittance: ref,
      module_size: module_size
    ).html_safe
  rescue GiroCode::Error => e
    Rails.logger.warn("GiroCode: #{e.message} (Invoice #{invoice.id})")
    nil
  end

  # #1171 (aus immoOS #1157 E4): GiroCode auf dem ANSCHREIBEN — daten-
  # getrieben über die Infoblock-Felder „Zahlbetrag" (+ optional
  # „Verwendungszweck"). IBAN/BIC: Identifier des Ausstellers (wie
  # Rechnung), sonst dessen erste Bankverbindung. Betrag komma-bewusst
  # via Dezimalbetrag (immoOS #1170).
  def document_giro_code_brief(document, module_size: 3)
    return nil unless document.brief?
    fields = document.document_fields.index_by { |f| TemplateMerge.normalize_key(f.label) }
    amount = Dezimalbetrag.parse(fields["zahlbetrag"]&.value)
    return nil unless amount&.positive?
    account = document.issuer&.bank_accounts&.ordered&.first
    iban = document.issuer_iban.presence || account&.iban
    return nil if iban.blank?
    GiroCode.svg(
      name:       document.issuer&.title,
      iban:       iban,
      bic:        document.issuer_bic.presence || account&.bic,
      amount:     amount,
      remittance: fields["verwendungszweck"]&.value,
      module_size: module_size
    ).html_safe
  rescue GiroCode::Error => e
    Rails.logger.warn("GiroCode: #{e.message} (Document #{document.id})")
    nil
  end

  # #544/#761: USt-IdNr kommt aus dem IDs-Bereich (Identifier mit passendem
  # Label). Die alte vat_id-Spalte ist entfernt (#761).
  def document_vat_id(ki)
    return nil unless ki
    idr = ki.identifiers.detect { |i| i.label.to_s =~ /ust.?-?id|umsatzsteuer|vat/i }
    idr&.value.presence
  end

  # #532: Geld-Formatierung deutsch (1.234,56 €).
  def document_euro(amount)
    number_to_currency(amount, unit: "€", separator: ",", delimiter: ".", format: "%n %u")
  end
end
