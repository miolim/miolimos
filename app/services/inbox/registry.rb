module Inbox
  # Registry für Processors — UI fragt diese Liste ab um den Picker zu
  # bauen. Reihenfolge entspricht Default-Anzeige.
  class Registry
    def self.all
      [
        Processors::MarkdownToKi,
        Processors::ImageToKi,      # #609 v2: Bild-Upload → Bild-KI
        Processors::OfficeToKi,     # #2759: Word/Excel/PowerPoint → Markdown-KI
        Processors::PdfBibImport,
        Processors::YoutubeTranscribe,
        Processors::AudioTranscribe,  # #1492: MP3/M4A hinter einer Adresse (Podcast-Folge)
        Processors::TedTranscript,    # #778: TED-Talk → offizielles Transkript
        Processors::MarkdownUrl,      # #799: Link auf .md-Datei → formattreue KI
        Processors::WebClip,
        Processors::DocumentImport,  # #934: Rechnung/Anschreiben-Eingang
        Processors::AiTransform
      ]
    end

    def self.find(kind)
      all.find { |p| p.kind == kind.to_s }
    end
  end
end
