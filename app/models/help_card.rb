# #1677 (aus immoOS #1658 übernommen; Hans dort): Hilfe zu einer Programm-Card — aufgerufen über das
# Fragezeichen im Card-Rücken.
#
# Zwei Bereiche mit unterschiedlichem Schreibrecht:
#   user_body    — was die Hausverwaltung sich selbst notiert (alle dürfen)
#   program_body — die Erklärung des Programms (nur Administratoren)
#
# Der Schlüssel ist die KARTEN-ART, nicht der einzelne Datensatz: Die Hilfe zur
# Grundstücks-Card gilt für jedes Grundstück. Optional mit Reiter dahinter,
# getrennt durch einen Punkt — „property.settlement". Der Punkt statt „#",
# damit der Schlüssel ohne Umkodierung in URL und Stack-Parameter passt.
class HelpCard < ApplicationRecord
  # Schlüssel-Zeichen bewusst eng: Karten-Arten und Reiternamen bestehen aus
  # Kleinbuchstaben, Ziffern, "_", ":" (list:persons) und dem Reiter-Punkt.
  KEY_RE = /\A[a-z0-9_:]+(\.[a-z0-9_]+)?\z/

  validates :key, presence: true, uniqueness: true, format: { with: KEY_RE }

  # immoOS #1734 (Hans): Entwurf und Veröffentlichung. `program_body` ist die
  # veröffentlichte Fassung, `entwurf_body` der Entwurf daneben — sichtbar nur
  # für Administratoren, bis er veröffentlicht wird.
  belongs_to :entwurf_actor, class_name: "Actor", optional: true

  scope :mit_inhalt, -> {
    where("COALESCE(user_body, '') <> '' OR COALESCE(program_body, '') <> ''")
  }
  scope :mit_entwurf, -> { where("COALESCE(entwurf_body, '') <> ''") }

  def self.fuer(key) = find_or_initialize_by(key: key.to_s)

  # #2847 (aus immoOS #2547 übernommen; Hans dort: „Marker auch angezeigt
  # werden, wenn die Hilfecard nicht geöffnet ist"): Welche Hilfe gilt für
  # eine Card mit diesem offenen Reiter? Die zum Reiter, wenn es sie gibt —
  # sonst die der Karte (dieselbe Wahl wie das Fragezeichen). nil, wenn keine
  # Inhalt hat.
  def self.geltende(key, entwuerfe: false)
    [key.to_s, basis_schluessel(key)].uniq.each do |k|
      h = find_by(key: k)
      return h if h && (h.user_body.present? || h.program_body.present? || (entwuerfe && h.entwurf?))
    end
    nil
  end

  MARKER_RE = /:(ui|icon|feld|bereich):([a-z0-9_.-]{1,80}):/

  # Die Marker des sichtbaren Textes — [[art, schluessel], …], ohne Doppelte.
  # Den Entwurf sieht nur, wer ihn auch in der Card sieht (#1737).
  def marker(entwuerfe: false)
    texte = [user_body, (entwuerfe && entwurf? ? entwurf_body : program_body)]
    texte.compact.flat_map { |t| t.scan(MARKER_RE) }.uniq
  end

  # Alle Schlüssel mit Inhalt — für die Anzeige des Fragezeichens im Rücken.
  # Eine Abfrage je Seitenaufbau, nicht eine je Card. #1734: Wer Entwürfe sehen
  # darf, sieht das Fragezeichen auch bei einer Hilfe, die nur als Entwurf besteht.
  def self.schluessel_mit_inhalt(entwuerfe: false)
    rel = entwuerfe ? mit_inhalt.or(mit_entwurf) : mit_inhalt
    rel.pluck(:key).to_set
  end

  def self.schluessel_mit_entwurf = mit_entwurf.pluck(:key).to_set

  # #1658 (Hans): „Vielleicht kann man das Icon noch etwas anders anzeigen, wenn
  # tatsächlich Text enthalten ist — damit man nicht ständig umsonst nach der
  # Hilfe schaut."
  def inhalt? = user_body.present? || program_body.present? || entwurf?

  def entwurf? = entwurf_body.present?

  # „Als Entwurf speichern" — der Entwurf ersetzt einen vorhandenen, die
  # veröffentlichte Fassung bleibt stehen. Ist er gleich der veröffentlichten,
  # gibt es nichts freizugeben.
  def entwurf_speichern(text, actor)
    if text.to_s.strip == program_body.to_s.strip
      entwurf_verwerfen
    else
      assign_attributes(entwurf_body: text, entwurf_at: Time.current, entwurf_actor: actor)
    end
  end

  # Speichern ohne Entwurf heißt: sofort veröffentlicht (Hans, #1734 a). Ein
  # liegender Entwurf ist damit erledigt — er wurde ja gerade bearbeitet.
  def veroeffentlichen(text = entwurf_body)
    assign_attributes(program_body: text)
    entwurf_verwerfen
  end

  def entwurf_verwerfen
    assign_attributes(entwurf_body: nil, entwurf_at: nil, entwurf_actor: nil)
  end

  # Die Karten-ART ohne Reiter. Gebraucht für das Fragezeichen im Rücken: Der
  # Server rendert es, ohne den offenen Reiter zu kennen, und zieht die
  # Schlüssel deshalb auf die Karte zusammen.
  def self.basis_schluessel(key) = key.to_s.split(".").first.to_s

  # ── Hilfe je Reiter (Stufe 2) ─────────────────────────────────────────
  # „property.settlement" ist die Hilfe zum Abrechnungs-Reiter der
  # Grundstücks-Card.
  #
  # #1658 R4 (Hans): „Wenn die Karte Reiter hat, gibt es zur Karte selbst keine
  # Hilfe, sondern nur zu den einzelnen Reitern." Deshalb gibt es auch keinen
  # Rückfall von einem Reiter auf die Karte — er hätte kein Ziel.
  def reiter = key.to_s.split(".")[1]

  def basis_schluessel = self.class.basis_schluessel(key)
end
