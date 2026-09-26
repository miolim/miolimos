# immoOS #1658 Stufe 3 (Hans): „Dann bitte weiter machen mit Stufe 2 und 3."
#
# Die Erklärungen des Programms sind Teil des Programms — sie gehören ins
# Repository, nicht nur in die Datenbank einer Instanz. Geschrieben werden sie
# dort, wo gearbeitet wird; gelesen werden sollen sie überall.
#
#   bin/rails help:export   Datenbank → db/help/<schluessel>.md   (danach committen)
#   bin/rails help:import   db/help/*.md → Datenbank              (läuft im Deploy)
#
# Nur `program_body` wandert. „Unsere Notiz" (`user_body`) gehört der Instanz,
# die sie geschrieben hat, und bleibt liegen.
#
# Schutz gegen Überschreiben: `program_digest` hält fest, wie der Text beim
# letzten Abgleich aussah. Weicht der Text in der Datenbank davon ab, hat ihn
# jemand vor Ort geändert — dann lässt der Import ihn stehen und meldet es.
module HelpCardSync
  ENDUNG = ".md"

  # Wo die Dateien liegen. Als Schalter, damit der Test in einem eigenen
  # Verzeichnis arbeiten kann statt im echten db/help.
  mattr_accessor :verzeichnis, default: Rails.root.join("db/help")

  # Vor dem Vergleich normalisiert: Die Datei endet immer mit Zeilenumbruch,
  # das Textfeld nicht. Ohne strip hielte der Abgleich diesen Unterschied für
  # eine Änderung vor Ort und ließe die Datei nie mehr durch (so geschehen
  # beim ersten Import von property).
  def self.digest(text) = Digest::SHA256.hexdigest(text.to_s.strip)

  # Der Schlüssel enthält ":" (list:persons). Im Dateinamen steht dafür "-";
  # Schlüssel selbst enthalten nie "-", der Rückweg ist also eindeutig.
  def self.dateiname(key) = "#{key.tr(":", "-")}#{ENDUNG}"

  def self.schluessel_aus_dateiname(name) = File.basename(name, ENDUNG).tr("-", ":")

  # ── Datenbank → Repository ───────────────────────────────────────────
  # #1734: Entwürfe liegen daneben in db/help/entwuerfe/ — gleicher Dateiname.
  ENTWURF_ORDNER = "entwuerfe"

  def self.entwurf_verzeichnis = verzeichnis.join(ENTWURF_ORDNER)

  def self.export!
    FileUtils.mkdir_p(verzeichnis)
    FileUtils.mkdir_p(entwurf_verzeichnis)
    bericht = { geschrieben: [], entfernt: [] }
    veroeffentlicht = {}
    entwuerfe = {}

    HelpCard.where.not(program_body: [nil, ""]).or(HelpCard.mit_entwurf).order(:key).each do |karte|
      if karte.program_body.present?
        veroeffentlicht[dateiname(karte.key)] = karte
        schreibe(verzeichnis.join(dateiname(karte.key)), karte.program_body, karte.key, bericht)
      end
      if karte.entwurf?
        entwuerfe[dateiname(karte.key)] = karte
        schreibe(entwurf_verzeichnis.join(dateiname(karte.key)), karte.entwurf_body, "#{karte.key} (Entwurf)", bericht)
      end
      # Der Text ist jetzt abgeglichen — ein Import danach ändert nichts mehr.
      karte.update_columns(program_digest: (digest(karte.program_body) if karte.program_body.present?),
                           entwurf_digest: (digest(karte.entwurf_body) if karte.entwurf?))
    end

    # Eine gelöschte Erklärung muss auch die Datei verlieren, sonst kommt sie
    # beim nächsten Import zurück. #1734: ebenso ein veröffentlichter oder
    # verworfener Entwurf.
    [[verzeichnis, veroeffentlicht, ""], [entwurf_verzeichnis, entwuerfe, " (Entwurf)"]].each do |(ordner, aktuell, zusatz)|
      Dir.glob(ordner.join("*#{ENDUNG}")).each do |pfad|
        name = File.basename(pfad)
        next if aktuell.key?(name)

        File.delete(pfad)
        bericht[:entfernt] << "#{schluessel_aus_dateiname(name)}#{zusatz}"
      end
    end
    bericht
  end

  def self.schreibe(pfad, text, name, bericht)
    inhalt = text.to_s
    inhalt += "\n" unless inhalt.end_with?("\n")
    bericht[:geschrieben] << name unless pfad.exist? && pfad.read == inhalt
    pfad.write(inhalt)
  end

  # ── Repository → Datenbank ───────────────────────────────────────────
  def self.import!
    bericht = { angelegt: [], aktualisiert: [], unveraendert: [], uebersprungen: [] }
    return bericht unless Dir.exist?(verzeichnis)

    Dir.glob(verzeichnis.join("*#{ENDUNG}")).sort.each do |pfad|
      key = schluessel_aus_dateiname(pfad)
      text = File.read(pfad).strip
      next if text.blank?
      # Eine Datei, die kein gültiger Schlüssel ist, wird nicht stillschweigend
      # zu einer Karte — sie ist ein Versehen.
      next unless HelpCard::KEY_RE.match?(key)

      karte = HelpCard.fuer(key)
      if karte.new_record?
        karte.update!(program_body: text, program_digest: digest(text))
        bericht[:angelegt] << key
      elsif karte.program_body.to_s.strip == text
        # Schon gleich — nur den Abgleichsstand nachziehen.
        karte.update_columns(program_digest: digest(text))
        bericht[:unveraendert] << key
      elsif karte.program_body.blank? || digest(karte.program_body) == karte.program_digest
        karte.update!(program_body: text, program_digest: digest(text))
        bericht[:aktualisiert] << key
      else
        # Vor Ort geändert: Der lokale Text gewinnt. Wer ihn behalten will,
        # exportiert ihn und committet die Datei.
        bericht[:uebersprungen] << key
      end
    end
    entwuerfe_importieren!(bericht)
    bericht
  end

  # #1734: Entwürfe aus db/help/entwuerfe/.
  #
  #   * Neuer oder geänderter Entwurf im Repository → Entwurf in der Datenbank,
  #     sofern der dortige nicht vor Ort geändert wurde.
  #   * Entwurf = veröffentlichte Fassung → es gibt nichts freizugeben.
  #   * Hat ihn jemand vor Ort veröffentlicht oder verworfen (Entwurf leer, der
  #     Abgleichsstand kennt die Datei aber schon), bleibt es dabei — bis zum
  #     Export, der die Datei dann entfernt.
  #   * Steht zum Entwurf KEINE veröffentlichte Datei mehr im Repository, war
  #     der Text zurückgezogen (Hans, #1734 d: „alle Texte, die ich noch nicht
  #     geändert habe, als Entwurf"). Die veröffentlichte Fassung fällt weg —
  #     aber nur, solange sie vor Ort unverändert ist.
  #   * Ist die Entwurfsdatei weg (veröffentlicht oder verworfen, dann
  #     exportiert), verschwindet auch der unveränderte Entwurf.
  def self.entwuerfe_importieren!(bericht)
    dateien = Dir.exist?(entwurf_verzeichnis) ? Dir.glob(entwurf_verzeichnis.join("*#{ENDUNG}")).sort : []
    mit_datei = []

    dateien.each do |pfad|
      key = schluessel_aus_dateiname(pfad)
      text = File.read(pfad).strip
      next if text.blank? || !HelpCard::KEY_RE.match?(key)

      mit_datei << key
      karte = HelpCard.fuer(key)
      zurueckziehen(karte) unless verzeichnis.join(dateiname(key)).exist?

      entwurf_lokal_geaendert = karte.entwurf? && digest(karte.entwurf_body) != karte.entwurf_digest
      if karte.program_body.to_s.strip == text
        karte.entwurf_verwerfen unless entwurf_lokal_geaendert
        karte.entwurf_digest = digest(text)
      elsif entwurf_lokal_geaendert || (!karte.entwurf? && karte.entwurf_digest == digest(text))
        bericht[:uebersprungen] << "#{key} (Entwurf)"
      elsif karte.entwurf_body.to_s.strip != text
        karte.assign_attributes(entwurf_body: text, entwurf_at: Time.current, entwurf_actor: nil,
                                entwurf_digest: digest(text))
        bericht[:aktualisiert] << "#{key} (Entwurf)"
      end
      karte.save! if karte.changed?
    end

    HelpCard.mit_entwurf.where.not(key: mit_datei).find_each do |karte|
      next unless digest(karte.entwurf_body) == karte.entwurf_digest

      karte.entwurf_verwerfen
      karte.entwurf_digest = nil
      karte.save!
    end
  end

  def self.zurueckziehen(karte)
    return if karte.program_body.blank? || digest(karte.program_body) != karte.program_digest

    karte.assign_attributes(program_body: nil, program_digest: nil)
  end

  # ── Was steht aus? (#1666) ───────────────────────────────────────────
  #
  # Hans' Frage war: „Wie bekommst Du mit, dass ein Hilfetext im Interface
  # angepasst wurde und deshalb auch im Code nachgezogen werden muss?" Bis
  # hierher gar nicht — der Import meldet es nur im Deploy-Protokoll, also
  # genau dann, wenn niemand hinsieht. Diese Abfrage fragt es aktiv ab, ohne
  # etwas zu ändern; sie läuft zu Beginn jedes Inbox-Laufs auf beiden
  # Instanzen.
  #
  #   :vor_ort_geaendert  Datenbank ≠ Datei UND der Text weicht vom letzten
  #                       Abgleich ab → jemand hat ihn im Programm bearbeitet.
  #                       Handlung: help:export, Datei committen, ausrollen.
  #   :nur_datenbank      Erklärung existiert, aber keine Datei → wurde nie
  #                       exportiert, andere Instanzen kennen sie nicht.
  #   :programm_neuer     Datei ≠ Datenbank, aber der lokale Text ist
  #                       unverändert seit dem letzten Abgleich → der nächste
  #                       Import zieht ihn nach. Keine Handlung nötig.
  #   :nur_repository     Datei ohne Karte in dieser Datenbank → kommt mit dem
  #                       nächsten Import. Keine Handlung nötig.
  def self.rueckstand
    bericht = { vor_ort_geaendert: [], nur_datenbank: [], programm_neuer: [], nur_repository: [] }
    dateien = Dir.exist?(verzeichnis) ? Dir.glob(verzeichnis.join("*#{ENDUNG}")).sort : []
    gesehen = []

    HelpCard.where.not(program_body: [nil, ""]).order(:key).each do |karte|
      gesehen << karte.key
      fall = stand(karte)
      bericht[fall] << karte.key if fall
    end

    dateien.each do |pfad|
      key = schluessel_aus_dateiname(pfad)
      bericht[:nur_repository] << key unless gesehen.include?(key)
    end
    entwurf_rueckstand(bericht)
    bericht
  end

  # #1734: Entwürfe, die vor Ort entstanden, geändert, veröffentlicht oder
  # verworfen wurden — alles Fälle für help:export.
  def self.entwurf_rueckstand(bericht)
    dateien = Dir.exist?(entwurf_verzeichnis) ? Dir.glob(entwurf_verzeichnis.join("*#{ENDUNG}")) : []
    mit_datei = dateien.to_h { |p| [schluessel_aus_dateiname(p), File.read(p).strip] }

    HelpCard.mit_entwurf.each do |karte|
      datei = mit_datei[karte.key]
      if datei.nil?
        bericht[:nur_datenbank] << "#{karte.key} (Entwurf)" unless digest(karte.entwurf_body) == karte.entwurf_digest
      elsif datei != karte.entwurf_body.to_s.strip && digest(karte.entwurf_body) != karte.entwurf_digest
        bericht[:vor_ort_geaendert] << "#{karte.key} (Entwurf)"
      end
    end
    mit_datei.each do |key, text|
      karte = HelpCard.find_by(key: key)
      next if karte.nil? || karte.entwurf? || karte.entwurf_digest != digest(text)

      bericht[:vor_ort_geaendert] << "#{key} (Entwurf veröffentlicht/verworfen)"
    end
  end

  # immoOS #1666 (Hans: „a) bitte"): derselbe Befund für EINE Karte — die
  # Hilfe-Card zeigt ihn Administratoren an Ort und Stelle. Wer den Text
  # schreibt, sieht damit sofort, dass er noch nicht bei den anderen Instanzen
  # ist; die Abfrage oben hängt an den Läufen des Agenten, dieser Hinweis nicht.
  #
  # → :vor_ort_geaendert, :nur_datenbank, :programm_neuer oder nil (einig bzw.
  #   keine Erklärung vorhanden).
  def self.stand(karte)
    return nil if karte.nil? || karte.program_body.blank?

    pfad = verzeichnis.join(dateiname(karte.key))
    return :nur_datenbank unless pfad.exist?
    return nil if pfad.read.strip == karte.program_body.to_s.strip

    digest(karte.program_body) == karte.program_digest ? :programm_neuer : :vor_ort_geaendert
  end

  # Die beiden Fälle, die jemand anfassen muss.
  HANDLUNG = %i[vor_ort_geaendert nur_datenbank].freeze

  # Nur die Fälle, die jemand anfassen muss.
  def self.rueckstand?
    b = rueckstand
    b[:vor_ort_geaendert].any? || b[:nur_datenbank].any?
  end
end
