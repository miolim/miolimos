module Api
  module V1
    class TaskTopicsController < BaseController
      # #1838: Dieser Endpunkt nahm JEDE Themen-Id entgegen — `Topic.find(…)`
      # ohne Sichtbarkeits- oder Schreibprüfung. Damit konnte ein Token-Inhaber
      # eine Aufgabe in ein Thema hängen, das er nie zu Gesicht bekommen darf;
      # die Regel aus #1675 galt nur im Web-Formular. Jetzt gilt sie hier
      # genauso (AgentActors sind davon bewusst ausgenommen, #602 S3).
      include TopicZuordnung

      # Nested under /api/v1/tasks/:task_id/topics
      # Business-Ressource ist Task (wir editieren eine Task-Assoziation),
      # also prüft AccessGate gegen "Task", nicht gegen "TaskTopic".
      def create
        task  = Task.visible_to(current_actor).find(params[:task_id])
        topic = erlaubtes_topic!(params.require(:topic_id), bestand: task.topics.to_a)
        position = params[:position].presence&.to_i || next_position_for(topic)

        link = TaskTopic.find_or_initialize_by(task: task, topic: topic)
        link.position = position
        link.save!

        render json: { data: { task_id: task.id, topic_id: topic.id, position: link.position } },
               status: :created
      end

      def destroy
        task  = Task.visible_to(current_actor).find(params[:task_id])
        # #1838: Auch Abhängen braucht die Erlaubnis — wer ein Thema nicht
        # sehen darf, soll die Aufgabe nicht daraus entfernen können.
        topic = erlaubtes_topic!(params[:id], bestand: task.topics.to_a)
        link  = TaskTopic.find_by!(task: task, topic: topic)
        link.destroy!
        head :no_content
      end

      private

      # Löst Slug ODER Id auf und wirft RecordNotFound, wenn der Handelnde das
      # Thema nicht sehen bzw. nicht bespielen darf — nach außen nicht von
      # einem nicht existenten Thema zu unterscheiden, und das ist richtig so.
      def erlaubtes_topic!(kennung, bestand:)
        erlaubte_topics([ kennung ], actor: current_actor, bestand: bestand).first ||
          raise(ActiveRecord::RecordNotFound, "Topic #{kennung} nicht verfügbar")
      end

      def controller_resource_type
        "Task"
      end

      def controller_action_to_capability
        case action_name
        when "destroy" then "update"
        else "update"
        end
      end

      def next_position_for(topic)
        (topic.task_topics.maximum(:position) || 0) + 1
      end
    end
  end
end
