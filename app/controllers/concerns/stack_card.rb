# #1838: Die Card-Action war dreizehnmal dieselbe Zeile.
#
#   def card
#     render partial: "<ressource>/blade_card", locals: { <name> => @<name> }, layout: false
#   end
#
# Dreizehn Kopien sind kein Schaden an sich — aber sie verschweigen, dass es
# hier eine Konvention gibt. Und wer eine neue Card-Art anlegt, sieht nicht,
# woran er sich halten soll. Genau diese Konvention bringt eine Engine später
# mit; sie steht jetzt an einer Stelle:
#
#   GET /<ressource>/:id/card  →  Partial "<ressource>/_blade_card"
#   mit genau einem local, das die vorher gesetzte Instanzvariable trägt.
#
# Aufruf im Controller — die `before_action`, die @task lädt, bleibt wo sie ist:
#
#   stack_card :task
#   stack_card :line, partial: "invoices/invoice_line_blade_card"
#   stack_card :item, ivar: :inbox_item
#
# Bewusst NICHT umgestellt sind die Card-Actions, die mehr tun als rendern:
# TopicsController (baut die Reiter-Listen vor), PdfCardsController (dekodiert
# die base64-Nutzlast), TreeFocusController (lädt zwei Knoten), KnowledgeStack
# (rendert den Rumpf) und PrintableResource (teilt sich die Action bereits
# zwischen Dokument und Rechnung). Eine Abstraktion, die auch die noch
# einfinge, würde mehr verstecken als sie spart.
module StackCard
  extend ActiveSupport::Concern

  class_methods do
    # local: Name des locals im Partial (und, wenn ivar fehlt, auch der
    #        Instanzvariable).
    # partial: abweichendes Partial, wenn es nicht "<ressource>/blade_card" ist.
    # ivar: abweichende Instanzvariable, wenn sie nicht wie das local heißt.
    def stack_card(local, partial: nil, ivar: nil)
      quelle = ivar || local
      define_method(:card) do
        render partial: partial || "#{controller_name}/blade_card",
               locals: { local => instance_variable_get(:"@#{quelle}") },
               layout: false
      end
    end
  end
end
