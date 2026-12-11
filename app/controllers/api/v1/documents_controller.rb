# #2871 (cca_builder, Hans in #2868): Anschreiben für Agenten. Ein Agent
# bereitet einen Brief als ENTWURF vor (Parteien, Betreff, Body-KI, Datum,
# Thema); final setzen, signieren und versenden bleibt in der Oberfläche
# bei Menschen. Darum: Status ist über die API weder setzbar noch änderbar,
# PATCH an einem finalen Dokument antwortet 403 wie `reject_if_locked`.
#
# Anders als die Themen-Zuordnung bei Aufgaben (TopicZuordnung lässt
# Unerlaubtes still fallen) antwortet hier jedes nicht auflösbare Feld mit
# 422 und nennt das Feld: Ein Brief mit stillschweigend fehlendem Empfänger
# fiele erst beim Drucken auf.
module Api
  module V1
    class DocumentsController < BaseController
      # Zunächst nur der Brief (NDA/Lastschrift bleiben in der Oberfläche).
      API_KINDS = %w[brief].freeze

      class Feldfehler < StandardError
        attr_reader :feld
        def initialize(feld, meldung)
          @feld = feld
          super(meldung)
        end
      end

      rescue_from Feldfehler do |e|
        render json: { error: e.message, code: "invalid", field: e.feld }, status: :unprocessable_entity
      end

      def show
        render_one(sichtbar.find(params[:id]), serializer: serializer)
      end

      def create
        kind = params[:kind].presence || "brief"
        raise Feldfehler.new("kind", "kind #{kind} ist über die API nicht anlegbar (nur: #{API_KINDS.join(', ')})") unless API_KINDS.include?(kind)

        doc = Document.new(kind: kind, status: :entwurf, creator: current_actor,
                           document_date: Date.current)
        felder_anwenden!(doc)
        doc.save!
        render_one(doc, serializer: serializer, status: :created)
      end

      def update
        doc = sichtbar.find(params[:id])
        unless doc.writable_by?(current_actor)
          raise AccessGate::Unauthorized, "#{current_actor.name} darf dieses Dokument nicht ändern"
        end
        if doc.locked?
          return render json: { error: "Dokument ist final (gesperrt).", code: "locked" }, status: :forbidden
        end
        if params.key?(:kind) && params[:kind].to_s != doc.kind
          raise Feldfehler.new("kind", "kind lässt sich nicht ändern")
        end
        felder_anwenden!(doc)
        doc.save!
        render_one(doc, serializer: serializer)
      end

      # Vorschau des Druckbilds, unsigniert — derselbe Render wie „PDF" in der
      # Oberfläche.
      def pdf
        doc  = sichtbar.find(params[:id])
        html = ::DocumentsController.render(template: "documents/rendered", layout: false,
                                            assigns: { document: doc, printable: doc, issuer: doc.issuer })
        send_data DocumentRenderer.pdf(doc, html), type: "application/pdf",
                  disposition: "inline", filename: "#{doc.kind}-#{doc.id}.pdf"
      rescue DocumentPdf::Error => e
        render json: { error: "PDF-Render fehlgeschlagen: #{e.message}", code: "render_failed" },
               status: :unprocessable_entity
      end

      private

      # Nur Anschreiben-Arten, die die API kennt; Papierkorb bleibt draußen.
      def sichtbar = visible(Document).where(kind: API_KINDS)

      def serializer
        ->(d) do
          {
            id: d.id,
            kind: d.kind,
            status: d.status,
            subject: d.subject,
            salutation: d.salutation,
            salutation_line: d.salutation_line,
            recipient_uuid: d.recipient_uuid,
            issuer_uuid: d.issuer_uuid,
            signer_uuid: d.signer_uuid,
            signer_role: d.signer_role,
            body_ki_uuid: d.body_ki_uuid,
            document_date: d.document_date,
            topic: d.topic&.slug,
            topic_id: d.topic_id,
            creator_id: d.creator_id,
            # Lesbar wie in der Oberfläche (documents_url würde : und , kodieren).
            url: "#{request.base_url}/documents?stack=list:documents,document:#{d.id}",
            pdf_url: pdf_api_v1_document_url(d),
            created_at: d.created_at,
            updated_at: d.updated_at
          }
        end
      end

      # Reihenfolge zählt: erst der Aussteller, dann der Unterzeichner (seine
      # Funktion kommt aus der Affiliation zum Aussteller).
      def felder_anwenden!(doc)
        doc.subject       = params[:subject]                if params.key?(:subject)
        doc.salutation    = params[:salutation].presence    if params.key?(:salutation)
        doc.document_date = datum(params[:document_date])   if params.key?(:document_date)
        doc.topic_id      = thema_id(params[:topic])        if params.key?(:topic)

        doc.recipient_uuid = ki!("recipient_uuid", KnowledgeItem.persons_and_orgs) if params.key?(:recipient_uuid)
        doc.body_ki_uuid   = ki!("body_ki_uuid", KnowledgeItem.all)                if params.key?(:body_ki_uuid)
        if params.key?(:issuer_uuid)
          doc.issuer_uuid = ki!("issuer_uuid", KnowledgeItem.issuers)
          doc.unterzeichner_an_aussteller_anpassen unless params.key?(:signer_uuid)
        end
        if params.key?(:signer_uuid)
          uuid = ki!("signer_uuid", KnowledgeItem.persons)
          doc.unterzeichner_setzen(uuid && KnowledgeItem.find_by(uuid: uuid))
        end
        doc.signer_role = params[:signer_role].to_s.strip if params.key?(:signer_role)
      end

      # Leer = lösen; sonst muss die KI im erlaubten Kreis liegen UND für den
      # Agenten sichtbar sein.
      def ki!(feld, scope)
        wert = params[feld].to_s.strip
        return nil if wert.blank?
        ki = scope.visible_to(current_actor).find_by(uuid: wert)
        raise Feldfehler.new(feld, "#{feld} #{wert} nicht gefunden oder hier nicht zulässig") unless ki
        ki.uuid
      end

      # Slug oder id; nur Themen, in die der Agent schreiben darf.
      def thema_id(roh)
        return nil if roh.blank?
        topic = Topic.find_by(slug: roh.to_s) || (roh.to_s.match?(/\A\d+\z/) && Topic.find_by(id: roh.to_i))
        unless topic && topic.visible_to?(current_actor) && topic.writable_by?(current_actor)
          raise Feldfehler.new("topic", "Thema #{roh} nicht gefunden oder nicht beschreibbar")
        end
        topic.id
      end

      def datum(roh)
        return Date.current if roh.blank?
        Date.iso8601(roh.to_s)
      rescue Date::Error
        raise Feldfehler.new("document_date", "document_date #{roh} ist kein Datum (JJJJ-MM-TT)")
      end
    end
  end
end
