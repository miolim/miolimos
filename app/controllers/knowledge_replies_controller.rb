# #384 Phase 3a (Hans, 2026-05-27): Reply-KI-Endpoint fuer
# Dialog-Beitraege an einer KI. Phase 3b ergaenzt analog Tasks als
# Parent. Reply-KIs sind eigenstaendige KIs mit item_type=:reply,
# parent_type=„KnowledgeItem\", parent_uuid=<parent.uuid>.
class KnowledgeRepliesController < ApplicationController
  include StellenFaden
  before_action :set_parent_ki

  skip_before_action :verify_authenticity_token, only: [:create, :update, :destroy]

  # GET /knowledge_items/:knowledge_item_uuid/replies
  # #232 (Hans, 2026-06-01): Liefert NUR das Replies-Listen-Frame-Fragment
  # fuer gezielte Live-Reloads (turbo-frame src), viewer-korrekt gerendert.
  def index
    # #2278 R3: mit ?anker=X die Liste eines Stellen-Fadens (Live-Nachladen).
    if params[:anker].present?
      render partial: "shared/stellen_faden_liste", locals: { eltern: @parent_ki, anker: stellen_anker(@parent_ki) }
    else
      render partial: "knowledge_items/replies_list", locals: { item: @parent_ki }
    end
  rescue StelleUnbekannt
    head :not_found
  end

  # GET /knowledge_items/:knowledge_item_uuid/replies/faden
  # #2278: Nebenfaden einer Antwort — ihre Antworten plus Eingabefeld, als
  # Frame-Fragment. Wird erst beim Aufklappen geladen (turbo-frame lazy), damit
  # nicht jede Antwort einer langen Aufgabe einen Editor mitbringt.
  def faden
    # #2278 R3: mit ?anker=X der Faden an einer markierten Stelle.
    if params[:anker].present?
      stellen_faden_rendern(@parent_ki, stellen_anker(@parent_ki))
    else
      render partial: "knowledge_items/nebenfaden",
             locals: { item: @parent_ki, focus_compose: params[:fokus].present? }
    end
  rescue StelleUnbekannt
    head :not_found
  end

  # POST /knowledge_items/:knowledge_item_uuid/replies
  # Body-Param: body (Markdown), optional draft (true|false).
  def create
    body  = params[:body].to_s
    draft = ActiveModel::Type::Boolean.new.cast(params[:draft])
    # #2278 R3: Antwort an eine markierte Stelle dieser KI (einer Antwort).
    anker = begin
      stellen_anker(@parent_ki)
    rescue StelleUnbekannt => e
      render plain: e.message, status: :unprocessable_content
      return
    end
    # FileProxy.create verlangt einen `title` (slugifiziert die Datei).
    # Wir uebergeben einen Platzhalter und nullen den Title nach dem
    # Anlegen — Reply-KIs zeigen `@author · zeit` als Identifikator
    # (display_label).
    placeholder = "Reply #{Time.current.strftime('%Y%m%d-%H%M%S')}"
    reply = FileProxy.create(
      actor:     current_actor,
      title:     placeholder,
      item_type: :reply,
      content:   body
    )
    reply.update!(
      title:        nil,
      parent_type:  "KnowledgeItem",
      parent_uuid:  @parent_ki.uuid,
      bezug_anker:  anker,
      published_at: draft ? nil : Time.current
    )
    # Topic-Vererbung: Reply uebernimmt die Topics des Parents,
    # damit es im Diskussions-Tab desselben Topics auftaucht.
    @parent_ki.topics.each do |topic|
      reply.knowledge_item_topics.find_or_create_by!(topic: topic)
    end
    # #518 (Hans, 2026-06-05): in der KI-Diskussion @-erwähnte Agenten
    # anstupsen (nur veröffentlichte Beiträge), analog zur Aufgaben-Antwort.
    unless draft
      # #2278: im Nebenfaden einer Aufgabe auch deren Bearbeiter.
      BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
    end
    respond_to do |format|
      format.turbo_stream do
        # #451 (Hans, 2026-06-01): nach Entwurf-Save den Compose
        # refokussieren (siehe task_replies_controller).
        render turbo_stream: antworten_neu_zeichnen(focus_compose: draft, anker: anker)
      end
      format.html { redirect_to knowledge_item_path(@parent_ki.uuid) }
    end
  end

  # PATCH /knowledge_items/:knowledge_item_uuid/replies/:id
  # Body-Param: body (optional), publish (optional, "1" → set
  # published_at=now). Nur eigene Reply, nur solange editable_by?.
  def update
    reply = KnowledgeItem.replies.find_by(uuid: params[:id])
    raise ActiveRecord::RecordNotFound unless reply
    unless reply.editable_by?(current_actor)
      head :forbidden and return
    end
    new_body = params[:body]
    if new_body.present?
      FileProxy.update(actor: current_actor, knowledge_item: reply, content: new_body)
    end
    if ActiveModel::Type::Boolean.new.cast(params[:publish]) && reply.published_at.nil?
      reply.update!(published_at: Time.current)
      # #2278: Ein veröffentlichter Entwurf weckte hier niemanden.
      BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
    end
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: antworten_neu_zeichnen(anker: reply.bezug_anker)
      end
      format.html { redirect_to knowledge_item_path(@parent_ki.uuid) }
    end
  end

  # DELETE /knowledge_items/:knowledge_item_uuid/replies/:id
  # #384 Phase 3d (Hans, 2026-05-27): Eigene letzte Reply loeschen.
  # editable_by? prueft „nur eigene, nur solange keine fremde Folge-
  # Reply existiert" — identische Regel wie fuer Edit.
  def destroy
    reply = KnowledgeItem.replies.find_by(uuid: params[:id])
    raise ActiveRecord::RecordNotFound unless reply
    # #536: Löschen eigener Beiträge immer erlaubt (deletable_by?), auch
    # nach fremder Folge-Antwort — anders als Bearbeiten.
    unless reply.deletable_by?(current_actor)
      head :forbidden and return
    end
    reply.destroy!
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: antworten_neu_zeichnen(anker: reply.bezug_anker)
      end
      format.html { redirect_to knowledge_item_path(@parent_ki.uuid) }
    end
  end

  private

  # #2278: Antworten an einer KI stehen an ZWEI möglichen Stellen — als
  # Antworten-Bereich der Card (knowledge_replies_<uuid>) und, wenn die KI
  # selbst eine Antwort ist, als Nebenfaden unter ihr (nebenfaden_inhalt_<uuid>).
  # Beide neu zeichnen; Turbo überspringt Ziele, die nicht im Dokument stehen.
  # #2278 R3: Antwort an einer Stelle → nur deren Faden.
  def antworten_neu_zeichnen(focus_compose: false, anker: nil)
    return [stellen_faden_stream(@parent_ki, anker, focus_compose: focus_compose)] if anker.present?

    streams = [
      turbo_stream.replace("knowledge_replies_#{@parent_ki.uuid}",
                           partial: "knowledge_items/replies_section",
                           locals: { item: @parent_ki, focus_compose: focus_compose })
    ]
    if @parent_ki.reply?
      streams << turbo_stream.replace("nebenfaden_inhalt_#{@parent_ki.uuid}",
                                      partial: "knowledge_items/nebenfaden_inhalt",
                                      locals: { item: @parent_ki, focus_compose: focus_compose })
    end
    streams
  end

  def set_parent_ki
    @parent_ki = find_visible!(KnowledgeItem, params[:knowledge_item_uuid])   # #1675
  end

  def controller_resource_type        = "KnowledgeItem"
  # #232: index ist reiner Lese-Zugriff (Listen-Fragment), Rest braucht update.
  def controller_action_to_capability = %w[index faden].include?(action_name) ? "read" : "update"
end
