# #384 Phase 3b (Hans, 2026-05-27): Reply-KI-Endpoint fuer
# Dialog-Beitraege an einer Task. Analog KnowledgeRepliesController,
# nur fuer Task-Eltern. Reply-KIs: item_type=:reply,
# parent_type=„Task", parent_id_int=<task.id>.
class TaskRepliesController < ApplicationController
  include AntwortAktionen
  before_action :set_parent_task

  skip_before_action :verify_authenticity_token, only: [:create, :update, :destroy]

  # GET /tasks/:task_id/replies
  # #232 (Hans, 2026-06-01): Liefert NUR das Replies-Listen-Frame-Fragment
  # (tasks/_replies_list, in einen turbo-frame gewickelt). Wird von Turbo
  # nachgeladen, wenn ein Reply-Live-Broadcast den Frame zum Reload anstoesst —
  # gerendert mit dem current_actor DIESER Session (viewer-korrekt).
  def index
    # #2278 R3: mit ?anker=X die Liste eines Stellen-Fadens (Live-Nachladen).
    if params[:anker].present?
      render partial: "shared/stellen_faden_liste", locals: { eltern: @parent_task, anker: stellen_anker(@parent_task) }
    else
      render partial: "tasks/replies_list", locals: { task: @parent_task }
    end
  rescue StelleUnbekannt
    head :not_found
  end

  # GET /tasks/:task_id/replies/faden?anker=X — #2278 R3: Stellen-Faden in der
  # Aufgabenbeschreibung (Inhalt für den lazy Frame bzw. mit zeile=1 die Zeile).
  def faden
    stellen_faden_rendern(@parent_task, stellen_anker(@parent_task) || raise(StelleUnbekannt))
  rescue StelleUnbekannt
    head :not_found
  end

  # #2321: Nebenfäden-Card — alle Fäden dieser Card als eigene Card im Stapel.
  # Als Frame-Anfrage (Live-Nachladen nach einem neuen Faden) nur die Liste.
  def feed
    teil = turbo_frame_request? ? "shared/nebenfaden_feed_liste" : "shared/nebenfaden_feed_card"
    render partial: teil, layout: false, locals: { wurzel: @parent_task }
  end

  # #2512: Antwort-Card — dasselbe Eingabefeld wie im Thread, als eigene Card
  # rechts neben der Aufgabe.
  def antwort_card
    render partial: "tasks/antwort_card", layout: false, locals: { task: @parent_task }
  end

  # create / update / destroy: AntwortAktionen (#2295 B1).

  # ── #2278 Stufe 2: Gespräch umsortieren ───────────────────────────────────
  # Antworten JSON; der Browser lädt danach die Card neu (gespraech_umbau_
  # controller). Recht: update an der Aufgabe (controller_action_to_capability).

  # PATCH /tasks/:task_id/replies/:id/verschieben  ziel=haupt|<uuid>, folgende=1
  def verschieben
    antwort = KnowledgeItem.replies.find_by!(uuid: params[:id])
    ziel = params[:ziel].to_s == "haupt" ? GespraechUmbau::HAUPTSTROM : KnowledgeItem.replies.find_by!(uuid: params[:ziel].to_s)
    bewegt = umbau.verschieben!(antwort, ziel: ziel, folgende: ActiveModel::Type::Boolean.new.cast(params[:folgende]))
    render json: { ok: true, verschoben: bewegt.size }
  rescue GespraechUmbau::Fehler => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # POST /tasks/:task_id/replies/faden_zurueckholen  eltern=task|<uuid>, anker
  def faden_zurueckholen
    bewegt = umbau.zurueckholen!(faden_eltern, params[:anker].presence)
    render json: { ok: true, verschoben: bewegt.size }
  rescue GespraechUmbau::Fehler => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # POST /tasks/:task_id/replies/faden_befoerdern  eltern=task|<uuid>, anker, titel
  def faden_befoerdern
    neu = umbau.befoerdern!(faden_eltern, params[:anker].presence, titel: params[:titel])
    render json: { ok: true, task_id: neu.id }
  rescue GespraechUmbau::Fehler => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # ── #2278 Stufe 3: Abschnitte ─────────────────────────────────────────────
  # PATCH /tasks/:task_id/replies/:id/abschnitt  titel (leer = Abschnitt weg)
  def abschnitt
    antwort = KnowledgeItem.replies.find_by!(uuid: params[:id])
    unless antwort.faden_aufgabe&.id == @parent_task.id
      render json: { error: "Antwort gehört nicht zu dieser Aufgabe" }, status: :unprocessable_content
      return
    end
    antwort.update!(abschnitt_titel: params[:titel].to_s.squish.presence)
    render json: { ok: true, titel: antwort.abschnitt_titel }
  end

  private

  def umbau = GespraechUmbau.new(@parent_task, actor: current_actor)

  def faden_eltern
    params[:eltern].to_s == "task" ? @parent_task : KnowledgeItem.replies.find_by!(uuid: params[:eltern].to_s)
  end

  # AntwortAktionen-Haken (#2295 B1).
  def antwort_eltern         = @parent_task
  def antwort_eltern_spalten = { parent_type: "Task", parent_id_int: @parent_task.id }
  def antwort_eltern_pfad    = task_path(@parent_task)

  # #2278 R3: Was nach einer Antwort-Aktion neu gezeichnet wird — der Antworten-
  # Bereich (Hauptstrom) bzw. der Stellen-Faden, dazu der Spine.
  def antwort_streams(anker: nil, focus_compose: false)
    zuerst =
      if anker.present?
        stellen_faden_stream(@parent_task, anker, focus_compose: focus_compose)
      else
        turbo_stream.replace("task_replies_#{@parent_task.id}",
                             partial: "tasks/replies_section",
                             locals:  { task: @parent_task, focus_compose: focus_compose })
      end
    [zuerst, spine_replace_stream]
  end

  # #919 (Hans, 2026-07-09): Der Entwurf-Stift am Task-Spine hängt u.a. an
  # betrachter-privaten Reply-Entwürfen (`creator_id: current_actor`). Der
  # globale Live-Broadcast rendert ohne current_actor und kann diesen privaten
  # Stift nicht liefern — deshalb den Spine hier, in der Antwort auf die eigene
  # Aktion (Entwurf anlegen/veröffentlichen/verwerfen), same-session mit-ersetzen.
  def spine_replace_stream
    turbo_stream.replace(
      "task_spine_#{@parent_task.id}",
      partial: "tasks/spine",
      locals:  { task: @parent_task }
    )
  end

  def set_parent_task
    @parent_task = find_visible!(Task, params[:task_id])   # #1675
  end

  def controller_resource_type        = "Task"
  # #232: index ist ein reiner Lese-Zugriff (Listen-Fragment), Rest braucht update.
  def controller_action_to_capability = %w[index faden feed].include?(action_name) ? "read" : "update"
end
