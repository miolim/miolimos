module Api
  module V1
    # #2818 (cca_builder): DELETE /api/v1/knowledge_items/:uuid/topics/:id
    # (:id = Slug oder Id) hängt ein Thema von einer KI ab. Rechte wie beim
    # Anhängen: Die KI muss für den Aufrufer schreibbar sein (sonst 403), das
    # Thema sichtbar und bearbeitbar (sonst 404 — nicht von einem fremden
    # Thema zu unterscheiden). Das Frontmatter der Datei zieht mit.
    class KnowledgeItemTopicsController < BaseController
      include TopicZuordnung

      def destroy
        item = KnowledgeItem.visible_to(current_actor).find(params[:knowledge_item_uuid])
        FileProxy.ensure_writable!(current_actor, item)
        topic = erlaubte_topics([ params[:id] ], actor: current_actor).first ||
                raise(ActiveRecord::RecordNotFound, "Topic #{params[:id]} nicht verfügbar")
        link = item.knowledge_item_topics.find_by!(topic: topic)

        # Erst die Datei mit den verbleibenden Themen schreiben (der Writer
        # hängt nur an, nie ab), dann die Verknüpfung lösen. Umgekehrt könnte
        # die Schreibprüfung im Writer an der eben entfernten Verknüpfung
        # scheitern.
        rest = item.topics.where.not(id: topic.id).pluck(:slug)
        FileProxy.update(actor: current_actor, knowledge_item: item, topics: rest)
        link.destroy!

        item.reload
        render json: { data: { uuid: item.uuid, topics: item.topics.pluck(:slug) } }
      end

      private

      def controller_resource_type
        "KnowledgeItem"
      end

      def controller_action_to_capability
        "update"
      end
    end
  end
end
