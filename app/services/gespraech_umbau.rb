# #2278 Stufe 2 (Hans: „OK, dann bitte Stufe 2 und 3 ergänzen."): Ein Gespräch
# nachträglich umsortieren — ohne vorher entscheiden zu müssen, ob etwas Haupt-
# oder Nebenfrage ist.
#
#   verschieben!       Antwort (wahlweise samt allen folgenden im Hauptstrom) in
#                      den Nebenfaden einer anderen Antwort — oder zurück in den
#                      Hauptstrom.
#   zurueckholen!      Einen ganzen Nebenfaden (an einer Antwort oder an einer
#                      Stelle) in den Hauptstrom holen.
#   befoerdern!        Einen Nebenfaden zur eigenen Aufgabe machen: neue
#                      Unteraufgabe, die Antworten ziehen mit, an der alten
#                      Stelle bleibt ein Verweis.
#
# Alles nur innerhalb des Gesprächs EINER Aufgabe. Antworten auf eine bewegte
# Antwort wandern von selbst mit (sie hängen an deren uuid).
class GespraechUmbau
  class Fehler < StandardError; end

  HAUPTSTROM = :haupt

  def initialize(task, actor:)
    @task  = task
    @actor = actor
  end

  # ziel: HAUPTSTROM oder eine Antwort aus diesem Gespräch.
  def verschieben!(antwort, ziel:, folgende: false)
    pruefe_im_gespraech!(antwort)
    bewegte = [antwort]
    if folgende && im_hauptstrom?(antwort)
      # #2295: nur Veröffentlichte — Entwürfe (eigene wie fremde) bleiben, wo sie sind.
      liste = KnowledgeItem.replies_for(@task)
      bewegte = liste.drop_while { |r| r.uuid != antwort.uuid }
    end

    unless ziel == HAUPTSTROM
      pruefe_im_gespraech!(ziel)
      raise Fehler, "Eine Antwort kann nicht in ihren eigenen Nebenfaden" if bewegte.any? { |b| b.uuid == ziel.uuid }
      if vorfahren(ziel).any? { |v| bewegte.any? { |b| b.uuid == v.uuid } }
        raise Fehler, "Das Ziel liegt im Nebenfaden der verschobenen Antwort"
      end
    end

    umhaengen!(bewegte, ziel)
    bewegte
  end

  # Ein ganzer Faden (eltern + anker; anker nil = Nebenfaden an der ganzen
  # Antwort) zurück in den Hauptstrom.
  def zurueckholen!(eltern, anker = nil)
    antworten = faden(eltern, anker)
    raise Fehler, "Der Nebenfaden ist leer" if antworten.empty?
    umhaengen!(antworten, HAUPTSTROM)
    antworten
  end

  # Ein Faden wird zur eigenen Aufgabe. Liefert die neue Aufgabe.
  def befoerdern!(eltern, anker = nil, titel: nil)
    antworten = faden(eltern, anker)
    raise Fehler, "Der Nebenfaden ist leer" if antworten.empty?

    titel = titel.presence || titel_aus(antworten.first.body)
    neu = nil
    Task.transaction do
      neu = Task.create!(
        title:       titel,
        description: beschreibung_fuer(eltern, anker),
        creator:     @actor,
        assignee:    @task.assignee,
        skip_default_assignee: true,
        status:      :open,
        published_at: Time.current,
        parent_id:   @task.id
      )
      neu.topics = @task.topics.to_a
      antworten.each do |r|
        r.update!(parent_type: "Task", parent_id_int: neu.id, parent_uuid: nil, bezug_anker: nil)
      end
      # Verweis an der alten Stelle — der Faden bleibt so als Zeile sichtbar.
      # #2295: IN der Transaktion; scheiterte er, war der Faden von der alten
      # Stelle aus nicht mehr auffindbar.
      verweis!(eltern, anker, "→ Ausgelagert in die Aufgabe [[##{neu.id}]].")
    end
    BuilderInboxPoke.poke_assignee(neu, except: @actor, note: "Aus #{@task.id} ausgelagerte Aufgabe ##{neu.id}")
    neu
  end

  private

  # #2295: nur Veröffentlichte — Entwürfe gehören ihrem Autor und wandern nicht
  # mit (vorher konnte der Titel der neuen Aufgabe aus einem fremden Entwurf stammen).
  def faden(eltern, anker)
    pruefe_im_gespraech!(eltern) unless eltern == @task
    KnowledgeItem.antworten_an(eltern).where(bezug_anker: anker.presence)
                 .where.not(published_at: nil).order(:published_at).to_a
  end

  # #2295: EINE Transaktion — vorher konnte der Schreibschutz mitten in der
  # Schleife zuschlagen und das Gespräch halb umsortiert zurücklassen.
  def umhaengen!(antworten, ziel)
    alt = antworten.first
    KnowledgeItem.transaction do
      antworten.each do |r|
        if ziel == HAUPTSTROM
          r.update!(parent_type: "Task", parent_id_int: @task.id, parent_uuid: nil, bezug_anker: nil)
        else
          r.update!(parent_type: "KnowledgeItem", parent_uuid: ziel.uuid, parent_id_int: nil, bezug_anker: nil)
        end
      end
    end
    # Die alte Stelle (Liste + Zähler) neu laden lassen — nach dem Commit.
    alt&.send(:broadcast_reply_frame_reload)
  end

  def pruefe_im_gespraech!(antwort)
    unless antwort.is_a?(KnowledgeItem) && antwort.reply? && antwort.faden_aufgabe&.id == @task.id
      raise Fehler, "Diese Antwort gehört nicht zum Gespräch von Aufgabe ##{@task.id}"
    end
  end

  def im_hauptstrom?(antwort)
    antwort.parent_type == "Task" && antwort.bezug_anker.blank?
  end

  def vorfahren(antwort)
    kette = []
    knoten = antwort
    10.times do
      eltern = knoten.parent
      break unless eltern.is_a?(KnowledgeItem) && eltern.reply?
      kette << eltern
      knoten = eltern
    end
    kette
  end

  def titel_aus(text)
    zeile = text.to_s.lines.map(&:strip).find(&:present?).to_s
    zeile = zeile.gsub(/==(?:\w+[|:])?(.*?)==(\^\w+)?/, '\1').gsub(/[*_`#>\[\]]/, "").squish
    zeile.truncate(80, separator: " ").presence || "Nebenfaden aus ##{@task.id}"
  end

  def beschreibung_fuer(eltern, anker)
    teile = ["Ausgelagert aus [[##{@task.id}]]."]
    if anker.present?
      text = eltern.is_a?(Task) ? eltern.description.to_s : eltern.body.to_s
      if (m = text.match(/==(?:\w+[|:])?((?:[^=]|=(?!=))+?)==\^#{Regexp.escape(anker)}/))
        teile << "> #{m[1].squish}"
      end
    elsif eltern.is_a?(KnowledgeItem)
      teile << "> #{titel_aus(eltern.body)}"
    end
    teile.join("\n\n")
  end

  def verweis!(eltern, anker, text)
    reply = FileProxy.create(actor: @actor, title: "Reply #{Time.current.strftime('%Y%m%d-%H%M%S')}",
                             item_type: :reply, content: text)
    spalten = eltern.is_a?(Task) ? { parent_type: "Task", parent_id_int: eltern.id } :
                                   { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid }
    reply.update!(title: nil, bezug_anker: anker.presence, published_at: Time.current, **spalten)
    # #2295: Themen der Aufgabe wie bei jeder Web-Antwort — sonst fehlt der
    # Verweis im Diskussions-Reiter des Themas.
    @task.topics.each { |t| reply.knowledge_item_topics.find_or_create_by!(topic: t) }
    reply
  end
end
