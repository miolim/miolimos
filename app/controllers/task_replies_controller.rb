# #384 Phase 3b (Hans, 2026-05-27): Reply-KI-Endpoint fuer
# Dialog-Beitraege an einer Task. Analog KnowledgeRepliesController,
# nur fuer Task-Eltern. Reply-KIs: item_type=:reply,
# parent_type=„Task", parent_id_int=<task.id>.
class TaskRepliesController < ApplicationController
  include StellenFaden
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

  # POST /tasks/:task_id/replies
  # Body-Param: body (Markdown), optional draft (true|false).
  def create
    body  = params[:body].to_s
    draft = ActiveModel::Type::Boolean.new.cast(params[:draft])
    # #2278 R3: Antwort an eine markierte Stelle der Beschreibung.
    anker = begin
      stellen_anker(@parent_task)
    rescue StelleUnbekannt => e
      render plain: e.message, status: :unprocessable_content
      return
    end
    placeholder = "Reply #{Time.current.strftime('%Y%m%d-%H%M%S')}"
    reply = FileProxy.create(
      actor:     current_actor,
      title:     placeholder,
      item_type: :reply,
      content:   body
    )
    reply.update!(
      title:         nil,
      parent_type:   "Task",
      parent_id_int: @parent_task.id,
      bezug_anker:   anker,
      published_at:  draft ? nil : Time.current
    )
    # Topic-Vererbung: Reply uebernimmt die Topics der Task,
    # damit es im Topic-Diskussions-Tab des Topics auftaucht.
    @parent_task.topics.each do |topic|
      reply.knowledge_item_topics.find_or_create_by!(topic: topic)
    end
    # #382 (Hans, 2026-06-03): veroeffentlichte Antwort auf eine Agenten-
    # Aufgabe -> den Agenten direkt anstupsen (Entwuerfe nicht, eigene
    # Antworten des Agenten nicht).
    # #2061: Dieselbe Regel wie beim Zuweisen — und sie prüft auch, ob der
    # Agent überhaupt noch aktiv ist. Hier stand die Bedingung ohne diese
    # Prüfung: Eine Antwort auf die Aufgabe eines ABGESCHALTETEN Agenten
    # tippte in dessen (nicht mehr existierende) Sitzung.
    unless draft
      # #2278: Regel steht in BuilderInboxPoke.antwort_veroeffentlicht.
      BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
      # #2073: Ein @-erwähnter Agent wurde hier NICHT geweckt — nur der
      # Bearbeiter. Im Antwort-Pfad eines Wissenseintrags gibt es die Regel
      # seit #518, im Antwort-Pfad einer Aufgabe fehlte sie. Hans schrieb
      # „@norm_tester Bitte einmal hier bestätigen" an eine Aufgabe, die MIR
      # zugewiesen war; dass norm_tester es trotzdem las, lag nur daran, dass
      # Hans ihm gleichzeitig eine eigene Aufgabe veröffentlichte.
      # Ist der Erwähnte auch der Bearbeiter, fängt der Debounce den zweiten
      # Weckruf ab (ein Lauf nimmt ohnehin alles mit).
    end
    respond_to do |format|
      format.turbo_stream do
        # #451 (Hans, 2026-06-01): nach Entwurf-Save den Compose
        # refokussieren, damit ein direkt folgendes Strg+Umschalt+Enter
        # (Entwurf veroeffentlichen) einen Tastatur-Fokus hat.
        render turbo_stream: antworten_streams(anker: anker, focus_compose: draft)
      end
      format.html { redirect_to task_path(@parent_task) }
    end
  end

  # PATCH /tasks/:task_id/replies/:id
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
      # #382: Entwurf-Antwort veroeffentlicht -> Agenten-Assignee anstupsen.
      # #2073: Erwähnte genauso — eine Antwort, die erst als Entwurf
      # entstand, darf nicht weniger bewirken als eine direkt veröffentlichte.
      BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
    end
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: antworten_streams(anker: reply.bezug_anker)
      end
      format.html { redirect_to task_path(@parent_task) }
    end
  end

  # DELETE /tasks/:task_id/replies/:id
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
        render turbo_stream: antworten_streams(anker: reply.bezug_anker)
      end
      format.html { redirect_to task_path(@parent_task) }
    end
  end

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

  # #2278 R3: Was nach einer Antwort-Aktion neu gezeichnet wird — der Antworten-
  # Bereich (Hauptstrom) bzw. der Stellen-Faden, dazu der Spine.
  def antworten_streams(anker: nil, focus_compose: false)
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
  def controller_action_to_capability = %w[index faden].include?(action_name) ? "read" : "update"
end
