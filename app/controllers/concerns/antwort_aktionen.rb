# #2295 B1 (Testaudit): Anlegen, Ändern und Löschen einer Antwort — EINMAL für
# Aufgaben (TaskRepliesController) und Wissenseinträge (KnowledgeRepliesController).
# Vorher teilten die beiden Controller 84 von rund 115 Zeilen, und jede Regel
# (Nebenfaden #2278, Stelle #2278 R3, Weck-Regel) musste in beiden im
# Gleichschritt geändert werden. Die Controller liefern nur noch:
#
#   antwort_eltern          — Aufgabe bzw. Wissenseintrag aus der Adresse
#   antwort_eltern_spalten  — parent_type + Fremdschlüssel für die Antwort
#   antwort_streams(anker:, focus_compose:) — was danach neu gezeichnet wird
#   antwort_eltern_pfad     — Rückweg für den HTML-Fall
#
# Geschichte der Regeln, die hier stehen: #384 (Reply-KIs), #382/#2073/#2278
# (Wecken, jetzt BuilderInboxPoke.antwort_veroeffentlicht), #451 (Entwurf
# refokussieren), #536 (eigene Beiträge immer löschbar), #2278 R3 (Stelle).
module AntwortAktionen
  extend ActiveSupport::Concern
  include StellenFaden

  # POST …/replies — body (Markdown), optional draft (true|false), bezug_anker.
  def create
    body  = params[:body].to_s
    draft = ActiveModel::Type::Boolean.new.cast(params[:draft])
    anker = begin
      stellen_anker(antwort_eltern)
    rescue StelleUnbekannt => e
      render plain: e.message, status: :unprocessable_content
      return
    end
    # FileProxy.create verlangt einen Titel (slugifiziert die Datei); Antworten
    # zeigen `@autor · zeit` statt Titel, darum Platzhalter und danach nil.
    reply = FileProxy.create(actor: current_actor, title: "Reply #{Time.current.strftime('%Y%m%d-%H%M%S')}",
                             item_type: :reply, content: body)
    reply.update!(title: nil, bezug_anker: anker, published_at: draft ? nil : Time.current,
                  **antwort_eltern_spalten)
    # Themen des Elternteils übernehmen — so erscheint die Antwort im
    # Diskussions-Reiter des Themas. (Sichtbarkeit kommt seit #2295 von der Wurzel.)
    antwort_eltern.topics.each { |t| reply.knowledge_item_topics.find_or_create_by!(topic: t) }
    BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor) unless draft
    antwort_fertig(anker: anker, focus_compose: draft)
  end

  # PATCH …/replies/:id — body (optional), publish (optional).
  def update
    reply = antwort_laden
    return head(:forbidden) unless reply.editable_by?(current_actor)
    FileProxy.update(actor: current_actor, knowledge_item: reply, content: params[:body]) if params[:body].present?
    if ActiveModel::Type::Boolean.new.cast(params[:publish]) && reply.published_at.nil?
      reply.update!(published_at: Time.current)
      # Eine Antwort, die erst als Entwurf entstand, darf nicht weniger
      # bewirken als eine direkt veröffentlichte.
      BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
    end
    antwort_fertig(anker: reply.bezug_anker)
  end

  # DELETE …/replies/:id — eigene Beiträge immer (#536); Kinder rücken nach (#2295).
  def destroy
    reply = antwort_laden
    return head(:forbidden) unless reply.deletable_by?(current_actor)
    reply.destroy!
    antwort_fertig(anker: reply.bezug_anker)
  end

  private

  # #2295: Die Antwort muss zum Elternteil der Adresse gehören. Vorher genügte
  # irgendeine uuid — eigene Antworten in einer unsichtbar gewordenen Aufgabe
  # ließen sich über die Adresse einer sichtbaren weiter ändern.
  def antwort_laden
    KnowledgeItem.antworten_an(antwort_eltern).find_by(uuid: params[:id]) || raise(ActiveRecord::RecordNotFound)
  end

  def antwort_fertig(anker:, focus_compose: false)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: antwort_streams(anker: anker, focus_compose: focus_compose) }
      format.html { redirect_to antwort_eltern_pfad }
    end
  end
end
