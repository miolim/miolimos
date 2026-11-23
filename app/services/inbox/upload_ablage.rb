module Inbox
  # Wo Dateien der Inbox auf der Platte landen — EINE Stelle für den
  # Datei-Upload (InboxItemUploads, #634) und den PDF-Abruf über eine
  # Adresse (#2437). Tagesordner unter `.uploads`, Zufallspräfix gegen
  # Namenskollisionen, Dateiname auf harmlose Zeichen reduziert.
  module UploadAblage
    module_function

    def wurzel
      Pathname.new(WikiImporter::INBOX_PATH).join(".uploads")
    end

    # Liefert den Zielpfad (Ordner existiert danach), schreibt noch nichts.
    def ziel_fuer(dateiname)
      dir = wurzel.join(Date.current.iso8601)
      FileUtils.mkdir_p(dir)
      dir.join("#{SecureRandom.hex(4)}-#{dateiname.to_s.gsub(/[^\w.\-]+/, '_')}")
    end
  end
end
