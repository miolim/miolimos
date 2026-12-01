module Api
  module V1
    class TopicsController < BaseController
      TOPIC_SERIALIZER = ->(t) do
        {
          id: t.id, name: t.name, slug: t.slug, description: t.description,
          status: t.status, color: t.color, template: t.template,
          team_id: t.team_id, creator_id: t.creator_id,
          # #2612: Ober-Topic (nil = oberste Ebene).
          parent_topic_id: t.parent_topic_id, parent_topic_slug: t.parent_topic&.slug,
          created_at: t.created_at, updated_at: t.updated_at
        }
      end

      def index
        scope = visible(Topic)
        scope = scope.where(status: params[:status])       if params[:status].present?
        scope = scope.where(template: ActiveModel::Type::Boolean.new.cast(params[:template])) if params.key?(:template)
        scope = scope.where(team_id: params[:team_id])     if params[:team_id].present?
        # #2612: Sub-Topics eines Topics (`?parent_topic_id=12`).
        scope = scope.where(parent_topic_id: params[:parent_topic_id]) if params[:parent_topic_id].present?
        render_collection(scope.order(:id), serializer: TOPIC_SERIALIZER)
      end

      def show
        render_one(visible(Topic).find(params[:id]), serializer: TOPIC_SERIALIZER)
      end

      def create
        topic = Topic.create!(permitted_attrs.merge(ober_topic_attrs).merge(creator: current_actor))
        render_one(topic, serializer: TOPIC_SERIALIZER, status: :created)
      end

      def update
        topic = Topic.find(params[:id])
        topic.update!(permitted_attrs.merge(ober_topic_attrs))
        render_one(topic, serializer: TOPIC_SERIALIZER)
      end

      def instantiate
        template = Topic.find(params[:id])
        new_topic = TopicTemplateService.instantiate(
          template,
          new_name: params.require(:new_name),
          creator:  current_actor,
          team_id:  params[:team_id]
        )
        render_one(new_topic, serializer: TOPIC_SERIALIZER, status: :created)
      rescue TopicTemplateService::NotATemplateError => e
        render json: { error: e.message, code: "not_a_template" }, status: :unprocessable_entity
      end

      private

      def controller_action_to_capability
        return "create" if action_name == "instantiate"
        super
      end

      # #2612 (palast_builder): Ober-Topic setzen — per `parent_topic_id` oder
      # `parent_topic_slug`; leerer Wert macht das Topic wieder zur obersten
      # Ebene. Das Ober-Topic muss für den Aufrufer sichtbar sein (sonst 404,
      # wie ein nicht existierendes); Zyklen weist das Modell ab (422).
      def ober_topic_attrs
        if params.key?(:parent_topic_slug)
          wert = params[:parent_topic_slug].to_s.strip
          return { parent_topic_id: nil } if wert.empty?
          { parent_topic_id: Topic.visible_to(current_actor).find_by!(slug: wert).id }
        elsif params.key?(:parent_topic_id)
          wert = params[:parent_topic_id].to_s.strip
          return { parent_topic_id: nil } if wert.empty?
          { parent_topic_id: Topic.visible_to(current_actor).find(wert).id }
        else
          {}
        end
      end

      def permitted_attrs
        params.permit(:name, :slug, :description, :status, :color, :template, :team_id)
      end
    end
  end
end
