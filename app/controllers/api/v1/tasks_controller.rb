module Api
  module V1
    class TasksController < BaseController
      # #1838: Themen beim Anlegen/Ändern mitgeben können — mit derselben
      # Sichtbarkeits- und Schreibregel wie im Web (#1675).
      include TopicZuordnung

      TASK_SERIALIZER = ->(t) do
        {
          id: t.id, title: t.title, description: t.description,
          status: t.status, priority: t.priority,
          due_date: t.due_date, completed_at: t.completed_at,
          assignee_id: t.assignee_id, creator_id: t.creator_id,
          parent_id: t.parent_id, communication_id: t.communication_id,
          wip_actor_id: t.wip_actor_id,
          tags: Array(t.tags),
          # #1838: Ohne das sieht der Aufrufer nicht, ob seine Zuordnung
          # angekommen ist — Unerlaubtes fällt bewusst still raus.
          topics: t.topics.map(&:slug),
          published_at: t.published_at,
          created_at: t.created_at, updated_at: t.updated_at
        }
      end

      # #384 Phase 3c (Hans, 2026-05-27): Comments-API serialisiert
      # jetzt Reply-KIs (item_type=:reply, parent_type="Task"). Shape
      # bleibt kompatibel zum bisherigen TaskComment-Output (id, task_id,
      # actor_id, actor_name, body, created_at) — `id` ist jetzt aber
      # ein UUID-String statt Integer (Hans-Spec „keine Schirme\",
      # direkt umstellen).
      # #2278: task_id explizit (eine Antwort im Nebenfaden hängt an einer
      # Antwort, nicht an der Aufgabe); in_reply_to = Bezugs-Antwort oder nil.
      COMMENT_SERIALIZER = ->(r, task_id = r.parent_id_int) do
        {
          id:          r.uuid,
          task_id:     task_id,
          in_reply_to: (r.parent_type == "KnowledgeItem" ? r.parent_uuid : nil),
          # #2278 R3: Anker der markierten Stelle (in der Beschreibung bzw. in
          # der Antwort in_reply_to), nil = ganzer Text.
          an_stelle:   r.bezug_anker,
          actor_id:   r.creator_id,
          actor_name: r.creator&.name,
          body:       r.body,
          created_at: r.published_at || r.created_at
        }
      end

      def index
        # #167: API-Inbox sieht nur veröffentlichte Aufgaben. Drafts
        # bleiben unsichtbar, bis Hans (oder ein anderer Web-User) sie
        # explizit freigibt.
        scope = visible(Task).published
        scope = scope.where(status:   params[:status])   if params[:status].present?
        scope = scope.where(priority: params[:priority]) if params[:priority].present?
        scope = scope.where(assignee_id: params[:assignee_id]) if params[:assignee_id].present?

        # tags-Filter: ?tag=bug → enthält "bug" (Postgres-Array-Operator).
        if params[:tag].present?
          scope = scope.where("tags && ARRAY[?]::varchar[]", Array(params[:tag]))
        end

        if params[:topic_id].present?
          scope = scope.joins(:task_topics).where(task_topics: { topic_id: params[:topic_id] })
                       .order("task_topics.position ASC")
        else
          scope = scope.order(:id)
        end
        render_collection(scope, serializer: TASK_SERIALIZER)
      end

      def show
        task = visible(Task).includes(:attachments).find(params[:id])
        # #384 Phase 3c (Hans, 2026-05-27): Reply-KIs sind jetzt die
        # universelle Beitrags-Form. `task.replies` liefert
        # KnowledgeItem-Records mit item_type=:reply.
        # #2278: Hauptstrom UND Nebenfäden, nach Zeit — Agenten lesen hier,
        # wer zuletzt geschrieben hat; eine Frage im Nebenfaden zählt mit.
        render json: {
          data: TASK_SERIALIZER.call(task),
          comments: task.faden_antworten.map { |r, _| COMMENT_SERIALIZER.call(r, task.id) },
          attachments: task.attachments.map { |a|
            {
              id: a.id,
              filename: a.original_filename,
              content_type: a.content_type,
              byte_size: a.byte_size,
              # API-Bearer-Pfad: streamt das Original-File mit Token-
              # Auth. WebFetch kann es mit Authorization-Header lesen.
              url: "#{request.base_url}/api/v1/tasks/#{task.id}/attachments/#{a.id}",
              created_at: a.created_at
            }
          }
        }
      end

      def create
        # #167: API-Creates sind per Default sofort veröffentlicht — der
        # Caller (Agent, Browser-Add-on, External Trigger) hat den Task
        # bewusst angelegt. Drafts existieren nur über die Web-UI.
        attrs = permitted_attrs.merge(creator: current_actor)
        attrs[:published_at] ||= Time.current
        task = Task.create!(attrs)
        # #1838: `topic_ids` nimmt Slugs ODER Zahlen-IDs — ein Agent kennt sein
        # Thema als „schuliq", nicht als 58.
        topics_ergaenzen(task, params[:topic_ids], actor: current_actor)
        # #2061: Erst NACH der Themen-Zuordnung anstupsen — der Agent sieht
        # seine Aufgabe sonst ohne das Thema, über das sie ihm gehört.
        BuilderInboxPoke.poke_assignee(task, except: current_actor,
                                       note: "Neue Aufgabe ##{task.id}: #{task.title}")
        render_one(task, serializer: TASK_SERIALIZER, status: :created)
      end

      def update
        task = Task.visible_to(current_actor).find(params[:id])
        vorher = task.assignee_id
        task.update!(permitted_attrs)
        # #2061: Umhängen auf einen Agenten ist dasselbe Ereignis wie das
        # Anlegen für ihn — nur beim Wechsel, sonst stupst jedes `status`-
        # oder `wip_actor_id`-PATCH den Bearbeiter an.
        if task.assignee_id != vorher
          BuilderInboxPoke.poke_assignee(task, except: current_actor,
                                         note: "Aufgabe ##{task.id} Dir zugewiesen: #{task.title}")
        end
        # #1838: Beim Ändern gilt Formular-Semantik — die übergebene Liste IST
        # die neue Zuordnung. Wer `topic_ids` weglässt, ändert daran nichts.
        topics_ersetzen(task, params[:topic_ids], actor: current_actor) if params.key?(:topic_ids)
        render_one(task, serializer: TASK_SERIALIZER)
      end

      def destroy
        Task.visible_to(current_actor).find(params[:id]).destroy!
        head :no_content
      end

      private

      def permitted_attrs
        params.permit(:title, :description, :status, :priority, :due_date,
                      :completed_at, :assignee_id, :parent_id, :communication_id,
                      :wip_actor_id,
                      tags: [])
      end
    end
  end
end
