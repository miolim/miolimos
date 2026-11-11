# #384 Phase 3a (Hans, 2026-05-27): Reply-KI-Endpoint fuer
# Dialog-Beitraege an einer KI. Phase 3b ergaenzt analog Tasks als
# Parent. Reply-KIs sind eigenstaendige KIs mit item_type=:reply,
# parent_type=„KnowledgeItem\", parent_uuid=<parent.uuid>.
class KnowledgeRepliesController < ApplicationController
  include AntwortAktionen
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

  # #2321: Nebenfäden-Card — alle Fäden dieser Card als eigene Card im Stapel.
  # Als Frame-Anfrage (Live-Nachladen nach einem neuen Faden) nur die Liste.
  def feed
    teil = turbo_frame_request? ? "shared/nebenfaden_feed_liste" : "shared/nebenfaden_feed_card"
    render partial: teil, layout: false, locals: { wurzel: @parent_ki }
  end

  # create / update / destroy: AntwortAktionen (#2295 B1).

  private

  # #2278: Antworten an einer KI stehen an ZWEI möglichen Stellen — als
  # Antworten-Bereich der Card (knowledge_replies_<uuid>) und, wenn die KI
  # selbst eine Antwort ist, als Nebenfaden unter ihr (nebenfaden_inhalt_<uuid>).
  # Beide neu zeichnen; Turbo überspringt Ziele, die nicht im Dokument stehen.
  # AntwortAktionen-Haken (#2295 B1).
  def antwort_eltern         = @parent_ki
  def antwort_eltern_spalten = { parent_type: "KnowledgeItem", parent_uuid: @parent_ki.uuid }
  def antwort_eltern_pfad    = knowledge_item_path(@parent_ki.uuid)

  # #2278 R3: Antwort an einer Stelle → nur deren Faden.
  def antwort_streams(anker: nil, focus_compose: false)
    return [stellen_faden_stream(@parent_ki, anker, focus_compose: focus_compose)] if anker.present?

    streams = [
      turbo_stream.replace("knowledge_replies_#{@parent_ki.uuid}",
                           partial: "knowledge_items/replies_section",
                           locals: { item: @parent_ki, focus_compose: focus_compose })
    ]
    if @parent_ki.reply?
      # #2321: replace_all — der Nebenfaden kann inline UND in der
      # Nebenfäden-Card stehen.
      streams << turbo_stream.replace_all("#nebenfaden_inhalt_#{@parent_ki.uuid}",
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
  def controller_action_to_capability = %w[index faden feed].include?(action_name) ? "read" : "update"
end
