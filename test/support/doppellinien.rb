require "nokogiri"

# #2843 (aus immoOS #1685 übernommen; Hans: „In der Regel sollen nicht zwei
# Linien unmittelbar aufeinander folgen.")
#
# Prüft GERENDERTES HTML: Eine Trennlinie (<hr> oder eine Hülle mit oberem
# Rand), auf die ohne sichtbaren Inhalt dazwischen die nächste folgt. Am
# Markup der Ansichten lässt sich das nur zum Teil ablesen — die zweite Linie
# kommt oft aus einem Partial (Abschnittstitel), und manche Doppelung entsteht
# erst, wenn ein Block dazwischen wegen der Daten nichts ausgibt (die Linie
# über einem Block, der bei den gegebenen Daten leer bleibt).
module Doppellinien
  INHALT = %w[input select textarea svg img button canvas iframe video].freeze
  UNSICHTBAR = %w[template script style head].freeze

  module_function

  # → Liste von Fundstellen (kurzer Auszug des Markups um die zweite Linie).
  def in(html)
    folge = []
    laufen(Nokogiri::HTML5.fragment(html), folge)
    folge.each_cons(2).filter_map { |a, b| b[1] if a[0] == :linie && b[0] == :linie }
  end

  def laufen(knoten, folge)
    knoten.children.each do |kind|
      if kind.text?
        folge << [:inhalt, nil] if kind.content.match?(/[[:graph:]]/)
      elsif kind.element?
        next if unsichtbar?(kind)

        if kind.name == "hr" || rand_oben?(kind)
          folge << [:linie, auszug(kind)]
          laufen(kind, folge) unless kind.name == "hr"
        elsif INHALT.include?(kind.name) && kind["type"] != "hidden"
          folge << [:inhalt, nil]
        else
          laufen(kind, folge)
        end
      end
    end
  end

  # Verborgenes zählt nicht — AUSSER den Reitern einer Card: Sie sind beim
  # Laden verborgen, aber jeder wird gesehen, sobald man ihn öffnet. Jeder
  # Reiter beginnt dabei eine neue Folge (eine Linie am Ende des einen und am
  # Anfang des nächsten stehen nie untereinander).
  def unsichtbar?(el)
    return true if UNSICHTBAR.include?(el.name)
    return false if el["data-simple-tabs-target"] == "panel"

    el.key?("hidden") || el["class"].to_s.split.include?("hidden") || el["style"].to_s.match?(/display:\s*none/)
  end

  def rand_oben?(el) = el["class"].to_s.split.include?("border-t")

  def auszug(el)
    vor = el.previous_element&.then { |v| v.text.squish.last(40) }
    nach = el.next_element&.then { |n| n.text.squish.first(40) }
    "…#{vor} ⟪#{el.name}.#{el['class'].to_s.split.first(3).join('.')}⟫ #{nach}…"
  end
end
