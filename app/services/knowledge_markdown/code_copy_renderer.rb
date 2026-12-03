# #2075 (Hans): „Kannst Du bei Code-Blöcken in Aufgaben/Antworten einen Button
# zum Kopieren in die Zwischenablage ergänzen?"
#
# Der Anlass war ein eingerückter Befehlsblock in einer Antwort, den Hans auf
# dem Handy von Hand markieren musste. Darum sitzt der Knopf HIER, im
# Markdown-Renderer: Aufgaben-Beschreibungen, Antworten und Wissenseinträge
# gehen alle durch ihn, und so steht die Regel an einer Stelle statt an drei.
#
# Warum serverseitig und nicht per Stimulus im Browser: Per JavaScript
# angebautes Markup übersteht keinen Turbo-Morph (#2002). Serverseitig
# gerendertes kommt bei jedem Neuaufbau mit.
#
# Vier Entscheidungen, die im Markup stecken:
#
#  1. **Kein Text im Attribut.** Der Knopf zeigt per `content`-Target auf das
#     `<code>`-Element; der vorhandene `copy-clipboard`-Controller liest
#     dessen `textContent`. Stünde der Code stattdessen in einem Attribut,
#     könnten Anführungszeichen, spitze Klammern und Umbrüche ihn zerreißen —
#     und er stünde zweimal im HTML.
#  2. **Der Knopf liegt INNERHALB des `<pre>`.** Die Nachbearbeitungs-Schritte
#     des Renderers maskieren `<pre>…</pre>` (Highlights, Zitate); innerhalb
#     fasst ihn also nichts an. Ein Wrapper außen wäre auch unkritisch — `pre`
#     steht nicht in `Blocks::BLOCK_TAGS`, die Block-Nummerierung verschiebt
#     sich dadurch nicht (nachgesehen, nicht vermutet) —, aber innen ist der
#     Eingriff kleiner.
#  3. **Kein Leerraum zwischen `<pre>`, Knopf und `<code>`.** In einem `<pre>`
#     ist jeder Umbruch sichtbar: Ein hübsch eingerücktes Markup hätte dem
#     Code eine Leerzeile vorangestellt. Darum wird hier zusammengesetzt und
#     nicht als Heredoc geschrieben.
#  4. **Immer sichtbar, nur dezent** (Hans' Wahl): Auf dem Handy gibt es kein
#     Darüberfahren, ein Hover-Knopf wäre dort unsichtbar. Am Rechner wird er
#     beim Zeigen deutlicher (`group-hover`).
#
# Code IM SATZ bekommt bewusst keinen Knopf — das sind meist einzelne Wörter,
# und ein Knopf hinter jedem zweiten Wort zerhackt den Absatz. Darum ist hier
# nur `block_code` überschrieben, nicht `codespan`.
class KnowledgeMarkdown
  class CodeCopyRenderer < Redcarpet::Render::HTML
    # Dasselbe Symbol wie am Antwort-Kopf („Link kopieren"), damit der Knopf
    # wiedererkennbar ist.
    # Verkettung mit explizitem `+` wie in blocks.rb: Ein Backslash zwischen
    # zwei %()-Literalen laesst Ruby das `/` in `</svg>` als Regexp lesen.
    COPY_ICON =
      %(<svg xmlns="http://www.w3.org/2000/svg" class="w-3.5 h-3.5" viewBox="0 0 24 24" ) +
      %(fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" ) +
      %(stroke-linejoin="round" aria-hidden="true">) +
      %(<rect x="9" y="9" width="11" height="11" rx="2"></rect>) +
      %(<path d="M5 15V5a2 2 0 0 1 2-2h8"></path></svg>)

    # #2320 (Hans): Lange Zeilen liefen nach rechts aus dem Blick (Scrollen
    # in der Card, auf dem Handy kaum zu sehen). Daneben darum ein zweiter
    # Knopf: Umbruch an/aus. Die Wahl gilt für ALLE Codeblöcke und bleibt
    # (Cookie `code_wrap` → Klasse `code-umbruch` auf <html>, wie beim
    # Dark-Mode). Pro Block ginge sie beim nächsten Morph verloren (#2002),
    # und wer einmal umbrechen will, will es meist überall.
    #
    # `p-2 sm:p-1`: Im Browser gemessen war der Knopf mit `p-1` genau
    # 22 x 22 px — unter jeder Empfehlung für eine Fingerfläche (32–44 px),
    # und das Handy war der ganze Anlass dieser Aufgabe. Auf kleinen Schirmen
    # also mehr Polsterung (30 px) bei gleich kleinem Symbol, ab `sm` wieder
    # knapp. „Dezent" heißt klein aussehen, nicht schwer zu treffen sein.
    LEISTE_CLASS = "absolute top-1 right-1 sm:top-1.5 sm:right-1.5 flex gap-0.5"
    BUTTON_CLASS = "p-2 sm:p-1 rounded border-0 bg-transparent " \
                   "cursor-pointer text-slate-400 opacity-60 group-hover:opacity-100 " \
                   "hover:text-slate-700 hover:bg-slate-200"

    # Symbol „Text umbrechen": Zeile, Zeile mit Rücklauf-Pfeil, kurze Zeile.
    WRAP_ICON =
      %(<svg xmlns="http://www.w3.org/2000/svg" class="w-3.5 h-3.5" viewBox="0 0 24 24" ) +
      %(fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" ) +
      %(stroke-linejoin="round" aria-hidden="true">) +
      %(<path d="M3 6h18"></path><path d="M3 12h15a3 3 0 1 1 0 6h-4"></path>) +
      %(<path d="m16 16-2 2 2 2"></path><path d="M3 18h7"></path></svg>)

    def block_code(code, language)
      beschriftung = esc(I18n.t("shared.code_copy.copy"))
      umbruch      = esc(I18n.t("shared.code_copy.wrap"))
      code_klasse  = language.present? ? %( class="language-#{esc(language)}") : ""

      %(<pre class="relative group" data-controller="copy-clipboard") +
        %( data-copy-clipboard-toast-value="#{esc(I18n.t('shared.code_copy.copied'))}">) +
        %(<span class="code-leiste #{LEISTE_CLASS}">) +
        %(<button type="button" class="code-umbruch-knopf #{BUTTON_CLASS}") +
        %( aria-label="#{umbruch}" title="#{umbruch}" data-i18n-key="shared.code_copy.wrap") +
        %( data-controller="code-wrap" data-action="click->code-wrap#toggle">#{WRAP_ICON}</button>) +
        %(<button type="button" class="#{BUTTON_CLASS}") +
        %( aria-label="#{beschriftung}" title="#{beschriftung}" data-i18n-key="shared.code_copy.copy") +
        %( data-action="click->copy-clipboard#copy">#{COPY_ICON}</button></span>) +
        %(<code#{code_klasse} data-copy-clipboard-target="content">#{esc(code)}</code></pre>\n)
    end

    private

    def esc(text) = ERB::Util.html_escape(text.to_s)
  end
end
