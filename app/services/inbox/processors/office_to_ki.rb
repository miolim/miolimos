module Inbox
  module Processors
    # #2759 (Hans, 2026-12-06): Word/Excel/PowerPoint aus dem Eingang als
    # Markdown-KI übernehmen. Vorher griff für ein .docx der Markdown-Processor
    # und starb am Binärinhalt; der Dokument-Eingang nimmt nur PDFs.
    # Die Umwandlung macht OfficeMarkdown (MarkItDown).
    class OfficeToKi < ProcessorBase
      def self.kind        = "office_to_ki"
      def self.label       = "Office-Datei als Wissens-KI anlegen"
      def self.description = "Word, Excel oder PowerPoint per MarkItDown in Markdown umwandeln und als Notiz-KI anlegen."

      def self.applies?(item)
        item.source_kind == "upload" && office?(item)
      end

      def self.office?(item)
        OfficeMarkdown.office?(item.external_path) || OfficeMarkdown.office?(item.payload["original_filename"])
      end

      def process!(item, actor:)
        path = item.external_path.to_s
        raise "Datei nicht gefunden: #{path}" unless File.exist?(path)

        markdown = OfficeMarkdown.convert(path)
        original = item.payload["original_filename"].presence || File.basename(path)

        ki = FileProxy.create(actor: actor, title: freier_titel(item), item_type: :note,
                              content: "#{markdown}\n\n---\n_Umgewandelt aus #{original}._")
        record_result(item, knowledge_item: ki)
        ki
      end

      private

      def freier_titel(item)
        base  = item.display_title.presence || "Office-Import #{Date.current.iso8601}"
        title = base
        n = 2
        while KnowledgeItem.by_title_ci(title).exists?
          title = "#{base} (#{n})"
          n += 1
        end
        title
      end
    end
  end
end
