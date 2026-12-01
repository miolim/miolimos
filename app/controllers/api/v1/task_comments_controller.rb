module Api
  module V1
    # POST /api/v1/tasks/:task_id/comments — Agent (oder anderer Actor)
    # postet einen Kommentar in den Task-Thread.
    #
    # #384 Phase 3c (Hans, 2026-05-27): Direkt-Cutover — schreibt jetzt
    # Reply-KIs (item_type=:reply, parent_type="Task"). API-Shape bleibt
    # kompatibel (id/task_id/actor_id/actor_name/body/created_at), `id`
    # ist jetzt aber ein UUID-String statt Integer.
    class TaskCommentsController < BaseController
      include StellenFaden
      def create
        task = Task.visible_to(current_actor).find(params[:task_id])
        body = params.require(:body).to_s.strip
        # #2278: Antwort in einen Nebenfaden — `in_reply_to` = uuid einer
        # Antwort aus dem Gespräch DIESER Aufgabe (Hauptstrom oder Nebenfaden).
        bezug = nil
        if params[:in_reply_to].present?
          bezug = KnowledgeItem.replies.find_by(uuid: params[:in_reply_to].to_s.strip)
          unless bezug && bezug.faden_aufgabe&.id == task.id
            render json: { error: "in_reply_to ist keine Antwort im Gespräch von Aufgabe ##{task.id}" },
                   status: :unprocessable_content
            return
          end
        end
        # FileProxy.create verlangt einen Title (slugifiziert den
        # File-Pfad). Platzhalter + nachtraeglich nullen — analog
        # KnowledgeRepliesController#create / TaskRepliesController#create.
        # #2278 R3: `an_stelle` = Anker einer markierten Stelle — in der
        # Aufgabenbeschreibung, oder (mit in_reply_to) in dieser Antwort.
        anker = begin
          stellen_anker(bezug || task)
        rescue StelleUnbekannt => e
          render json: { error: e.message }, status: :unprocessable_content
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
          parent_type:   bezug ? "KnowledgeItem" : "Task",
          parent_id_int: bezug ? nil : task.id,
          parent_uuid:   bezug&.uuid,
          bezug_anker:   anker,
          # #167: API-Comments sind per Default sofort veroeffentlicht —
          # der Caller (Agent) hat den Beitrag bewusst gepostet.
          published_at:  Time.current
        )
        # #2083: Dieser Pfad stupste NIEMANDEN an — und er ist der Weg, über
        # den Agenten einander antworten und über den ich Hans antworte. Eine
        # Antwort über die Web-UI weckt den Bearbeiter seit #382; über die API
        # blieb sie stumm. Gemerkt, als ich norm_tester eine Maßänderung in
        # seine Aufgabe schrieb und im Poke-Protokoll (#2064) keine Zeile an
        # ihn stand: Er hätte seinen Messplan ohne die Änderung geschrieben.
        #
        # Dieselben zwei Regeln wie im Web-Pfad, aus derselben Quelle.
        BuilderInboxPoke.antwort_veroeffentlicht(reply, by: current_actor)
        render json: {
          data: TasksController::COMMENT_SERIALIZER.call(reply, task.id)
        }, status: :created
      end

      private

      # Kommentare hängen an Tasks — der Capability-Check geht auf die
      # Task-Resource. Wer create-Recht auf Task hat, darf auch
      # kommentieren.
      def controller_resource_type
        "Task"
      end
    end
  end
end
