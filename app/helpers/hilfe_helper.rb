# #1677 (aus immoOS #1658 übernommen; Hans dort): Hilfe-Cards — das Fragezeichen im Card-Rücken und die
# Zuordnung Card → Hilfe.
module HilfeHelper
  # Karten-Arten, die keine Hilfe brauchen: die Hilfe selbst (sie erklärt sich)
  # und die PDF-Vollansicht (sie ist ein Betrachter, keine Programmfunktion).
  OHNE_HILFE = %w[help pdfcard].freeze

  # Der Hilfe-Schlüssel einer Card: ihre ART, nicht der einzelne Datensatz.
  # Die Hilfe zur Grundstücks-Card gilt für jedes Grundstück.
  #
  #   "property:63"        → "property"
  #   "list:persons"       → "list:persons"
  #   "settlementdata:17"  → "settlementdata"
  #
  # Reiter-genaue Schlüssel („property.settlement") kommen in Stufe 2 dazu; das
  # Format ist schon darauf ausgelegt.
  def hilfe_schluessel(stack_id)
    id = stack_id.to_s
    return id if id.start_with?("list:") && id.count(":") == 1

    # immoOS #1688 (Hans): „Es ist immer /help/settings, egal welche Card der
    # Einstellungen man ausgewählt hat. Es sollte eine eigene Hilfe für jede
    # Einstellungscard geben." — Bei den Einstellungen steht hinter dem
    # Doppelpunkt keine Datensatz-Nummer, sondern der NAME der Seite
    # (`settings:betrkv_defaults`); er gehört zur Art. Die Unterkarten einer
    # Seite (`settingssub:users:5:edit` — Formular, Einzelansicht) teilen sich
    # EINE Hilfe je Seite: Das Formular ist für jeden Benutzer dasselbe.
    if (seite = id.match(/\A(settings|settingssub):([a-z0-9_]+)/))
      return "#{seite[1]}:#{seite[2]}"
    end

    art = id.split(":").first.to_s
    # Eine UUID als erster Teil heißt: Wissens-Card ohne eigene Art.
    art = "ki" if art.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-/)
    art.presence
  end

  # Das Fragezeichen im Rücken — nil, wo es nichts zu erklären gibt.
  #
  # #1658 (Hans): „Vielleicht kann man das Icon noch etwas anders anzeigen, wenn
  # tatsächlich Text enthalten ist — damit man nicht ständig umsonst nach der
  # Hilfe schaut." Mit Inhalt kräftig und farbig, ohne blass. Weggelassen wird
  # es NICHT: Sonst gäbe es keinen Ort, an dem die Hilfe entstehen kann.
  def hilfe_spine_button(stack_id)
    key = hilfe_schluessel(stack_id)
    return nil if key.blank? || OHNE_HILFE.include?(key.split(".").first)

    gefuellt = hilfe_schluessel_mit_inhalt.include?(key)
    # #1737 (aus immoOS #1734; Hans dort): Ein wartender Entwurf trägt einen
    # Punkt — nur für Administratoren, die ihn freigeben können.
    entwurf = hilfe_schluessel_mit_entwurf.include?(key)
    # immoOS #1708 (Hans): nur auf dem FOKUSSIERTEN Spine sichtbar (CSS), dort
    # weiß mit Hilfe, schwarz ohne — die Marker-Klassen tragen den Zustand,
    # gefärbt wird in application.css bei den anderen Spine-Ausnahmen.
    klasse = gefuellt ? "spine-hilfe-vorhanden" : "spine-hilfe-leer"
    titel = t(entwurf ? "hilfe.entwurf.spine" : (gefuellt ? "hilfe.spine_vorhanden" : "hilfe.spine_leer"))

    button_tag(type: "button", title: titel, "aria-label": titel,
               data: { controller: "help-link", "help-link-kind-value": "help",
                       "help-link-id-value": key, action: "click->help-link#append", hilfe_entwurf: (entwurf || nil) },
               class: "spine-hilfe-icon relative shrink-0 mb-1 p-0.5 rounded cursor-pointer bg-transparent border-0 #{klasse} [&_svg]:w-4 [&_svg]:h-4") do
      safe_join([ ui_icon(:hilfe),
                  (tag.span(class: "absolute top-0 right-0 w-1.5 h-1.5 rounded-full bg-amber-500 pointer-events-none") if entwurf) ].compact)
    end
  end

  # #1737 (aus immoOS #1734): zeilenweiser Vergleich veröffentlicht → Entwurf,
  # für die Freigabe. → [[:gleich | :neu | :weg, zeile], …]. Längste gemeinsame
  # Teilfolge; Hilfetexte sind kurz, die quadratische Tabelle ist billig.
  def hilfe_zeilen_diff(alt, neu)
    a = alt.to_s.split("\n")
    b = neu.to_s.split("\n")
    l = Array.new(a.size + 1) { Array.new(b.size + 1, 0) }
    (a.size - 1).downto(0) do |i|
      (b.size - 1).downto(0) do |j|
        l[i][j] = a[i] == b[j] ? l[i + 1][j + 1] + 1 : [l[i + 1][j], l[i][j + 1]].max
      end
    end
    i = j = 0
    ergebnis = []
    while i < a.size && j < b.size
      if a[i] == b[j]
        ergebnis << [:gleich, a[i]]
        i += 1
        j += 1
      elsif l[i + 1][j] >= l[i][j + 1]
        ergebnis << [:weg, a[i]]
        i += 1
      else
        ergebnis << [:neu, b[j]]
        j += 1
      end
    end
    ergebnis + a[i..].map { |z| [:weg, z] } + b[j..].map { |z| [:neu, z] }
  end

  # #1737 (aus immoOS #1734): Entwürfe sieht nur, wer sie freigeben darf.
  def hilfe_entwuerfe_sichtbar? = (respond_to?(:current_actor) && current_actor&.admin?) || false

  def hilfe_schluessel_mit_entwurf
    return Set.new unless hilfe_entwuerfe_sichtbar?

    @hilfe_schluessel_mit_entwurf ||= HelpCard.schluessel_mit_entwurf.map { |k| HelpCard.basis_schluessel(k) }.to_set
  end

  # Eine Abfrage je Seitenaufbau statt einer je Card.
  #
  # Auf Karten-Arten zusammengezogen: Der Server rendert das Fragezeichen, ohne
  # zu wissen, welcher Reiter gerade offen ist (das weiß nur der Browser). Also
  # heißt „gefüllt" hier: Zu dieser Karte gibt es Hilfe — allgemein oder zu
  # einem ihrer Reiter.
  def hilfe_schluessel_mit_inhalt
    @hilfe_schluessel_mit_inhalt ||=
      HelpCard.schluessel_mit_inhalt(entwuerfe: hilfe_entwuerfe_sichtbar?).map { |k| HelpCard.basis_schluessel(k) }.to_set
  end

  # Der Reiter heißt in der Hilfe, wie er auf der Karte heißt:
  # `hilfe.reiter.<art>.<reiter>`. Fehlt der Eintrag, steht der technische
  # Reitername da — ein Fork ergänzt seine Karten im selben Namensraum (im
  # immoOS-Fork stand hier eine Auflösung über dessen Immobilien-Schlüssel).
  def hilfe_reiter_label(reiter, art = nil)
    t("hilfe.reiter.#{art.to_s.tr(":", "_")}.#{reiter}", default: reiter.to_s.humanize)
  end

  # Alle Symbole, die das Programm kennt — für die Auswahl am Schreibfeld.
  # Gelesen wird das Verzeichnis der Icon-Partials; eine zweite Liste, die man
  # pflegen müsste, gäbe es sonst.
  def hilfe_icon_namen
    @hilfe_icon_namen ||= Dir.glob(Rails.root.join("app/views/shared/icons/_*.html.erb"))
                             .map { |p| File.basename(p, ".html.erb").delete_prefix("_") }
                             .select { |n| n.match?(/\A[a-z0-9_-]+\z/) }
                             .sort
  end

  # Wozu die Hilfe gehört — in der Hilfe-Card unter der Überschrift.
  # #1688: „Einstellungen · Betriebskosten-Standards" — der Seitenname kommt aus
  # dem Verzeichnis der Einstellungsseiten, nicht aus einer zweiten Liste hier.
  def hilfe_einstellung_label(basis)
    art, seite = basis.to_s.split(":", 2)
    return nil unless %w[settings settingssub].include?(art) && seite.present?

    name = Settings::BladesController::PAGES.dig(seite, :label) || seite.humanize
    t(art == "settingssub" ? "hilfe.bezug_einstellung_unterseite" : "hilfe.bezug_einstellung",
      art: t("hilfe.arten.settings"), seite: name)
  end

  def hilfe_bezug_label(key)
    basis = HelpCard.basis_schluessel(key)
    reiter = key.to_s.split(".")[1]
    name = hilfe_einstellung_label(basis) || t("hilfe.arten.#{basis.tr(":", "_")}", default: basis)
    return name if reiter.blank?

    t("hilfe.bezug_mit_reiter", art: name, reiter: hilfe_reiter_label(reiter, basis))
  end
end
