# #2278 R3: Nebenfäden an markierten Stellen — Pfade je Elternteil und das
# Einsetzen der Faden-Zeilen unter die Absätze eines gerenderten Texts.
module StellenFadenHelper
  # Elemente, unter die eine Faden-Zeile gehört (die Markierung steht in ihnen).
  STELLEN_BLOECKE = %w[p li blockquote h1 h2 h3 h4 h5 h6 table].freeze

  def stellen_faden_schluessel(eltern, anker)
    "#{KnowledgeItem.faden_schluessel(eltern)}_#{anker}"
  end

  def stellen_faden_pfad(eltern, anker, **extra)
    if eltern.is_a?(Task)
      faden_task_replies_path(eltern, anker: anker, **extra)
    else
      faden_knowledge_item_replies_path(eltern.uuid, anker: anker, **extra)
    end
  end

  def stellen_liste_pfad(eltern, anker)
    eltern.is_a?(Task) ? task_replies_path(eltern, anker: anker) : knowledge_item_replies_path(eltern.uuid, anker: anker)
  end

  def stellen_antwort_anlegen_pfad(eltern)
    eltern.is_a?(Task) ? task_replies_path(eltern) : knowledge_item_replies_path(eltern.uuid)
  end

  def stellen_antwort_pfad(eltern)
    if eltern.is_a?(Task)
      ->(reply) { task_reply_path(eltern, reply.uuid) }
    else
      ->(reply) { knowledge_item_reply_path(eltern.uuid, reply.uuid) }
    end
  end

  # #2321: Marke einer Stelle mit Faden (siehe mit_stellen_faeden).
  # `user-select: none` (CSS): kein Teil einer Textauswahl.
  def faden_marke(ziel, zahl)
    tag.sup("↳#{zahl}", class: "faden-marke", title: t("shared.nebenfaeden.marke_title", count: zahl),
            data: { faden_ziel: ziel }).to_s
  end

  # Setzt unter jeden Absatz, in dem eine Stelle mit Faden steht, die Faden-
  # Zeile. Läuft NACH dem (gecachten, betrachter-neutralen) Markdown-Render, je
  # Betrachter — die Zahl hängt an dessen Entwürfen. Fäden, deren Markierung
  # aus dem Text verschwunden ist, stehen am Ende, damit nichts verloren geht.
  def mit_stellen_faeden(html, eltern)
    return html if eltern.nil?
    zahlen = KnowledgeItem.stellen_zahlen(eltern, viewer: current_actor)
    return html if zahlen.empty?

    doc = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    verwaist = []
    zahlen.sort.each do |anker, zahl|
      ziel = doc.at_css("[id='#{anker}']")
      zeile = render("shared/stellen_faden_zeile", eltern: eltern, anker: anker, zahl: zahl).to_s
      unless ziel
        verwaist << zeile
        next
      end
      # #2321: Marke `↳N` direkt hinter der Markierung — versteckt; sichtbar
      # nur, solange die Nebenfäden-Card offen ist (deren <style> blendet
      # dann die Zeile aus). Klick scrollt die Card zu diesem Faden.
      ziel.add_next_sibling(faden_marke(stellen_faden_schluessel(eltern, anker), zahl))
      block = ([ziel] + ziel.ancestors.to_a).find { |n| n.element? && STELLEN_BLOECKE.include?(n.name) } || ziel
      # In einer Liste gehört die Zeile IN den Punkt (ein <div> zwischen <li>
      # wäre kein gültiges HTML), sonst direkt hinter den Absatz.
      block.name == "li" ? block.add_child(zeile) : block.add_next_sibling(zeile)
    end
    verwaist.each { |zeile| doc.add_child(zeile) }
    doc.to_html.html_safe
  end
end
