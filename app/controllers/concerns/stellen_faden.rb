# #2278 R3 (Hans: „Gern A, bitte."): Nebenfaden an einer markierten STELLE
# der Aufgabenbeschreibung oder einer Antwort. Gemeinsam für die beiden
# Antwort-Controller (Aufgabe / Wissenseintrag) und die API — sonst stünde die
# Prüfung „gibt es diese Stelle?" in drei Fassungen.
module StellenFaden
  extend ActiveSupport::Concern

  class StelleUnbekannt < StandardError; end

  private

  # Der Anker aus den Parametern (`bezug_anker`, `an_stelle` oder `anker`),
  # geprüft gegen den Text des Elternteils: Er muss dort als `^anker` stehen
  # (Markierung oder Absatz-Anker). nil, wenn keiner übergeben wurde.
  def stellen_anker(eltern)
    anker = (params[:bezug_anker].presence || params[:an_stelle].presence || params[:anker].presence).to_s.strip
    return nil if anker.blank?
    text = eltern.is_a?(Task) ? eltern.description.to_s : eltern.body.to_s
    unless text.match?(/\^#{Regexp.escape(anker)}(?![A-Za-z0-9-])/)
      raise StelleUnbekannt, "Die Stelle ^#{anker} gibt es im Text nicht"
    end
    anker
  end

  # Turbo-Stream, der den Inhalt eines Stellen-Fadens (Liste + Eingabe) neu
  # zeichnet — nach Absenden, Bearbeiten, Löschen einer Antwort darin.
  def stellen_faden_stream(eltern, anker, focus_compose: false)
    # #2321: replace_all (CSS) statt replace (erste id) — derselbe Faden kann
    # inline UND in der Nebenfäden-Card stehen; beide sollen den neuen Stand
    # zeigen.
    turbo_stream.replace_all(
      "#stelle_inhalt_#{KnowledgeItem.faden_schluessel(eltern)}_#{anker}",
      partial: "shared/stellen_faden_inhalt",
      locals:  { eltern: eltern, anker: anker, focus_compose: focus_compose }
    )
  end

  # GET …/replies/faden?anker=X — Inhalt des Stellen-Fadens für den lazy Frame,
  # mit `zeile=1` die ganze (geöffnete) Zeile zum Einsetzen unter den Absatz.
  def stellen_faden_rendern(eltern, anker)
    if params[:zeile].present?
      render partial: "shared/stellen_faden_zeile",
             locals: { eltern: eltern, anker: anker, zahl: 0, offen: true }
    else
      render partial: "shared/stellen_faden",
             locals: { eltern: eltern, anker: anker, focus_compose: params[:fokus].present? }
    end
  end
end
