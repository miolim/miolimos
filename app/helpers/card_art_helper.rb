# #2849 (aus immoOS #1924 übernommen; Hans dort: „Wir haben mittlerweile so
# viele unterschiedliche Cards, dass nicht mehr allein aufgrund des Icons klar
# ist, um was es sich eigentlich handelt."): Jede Detail-Card nennt ihre ART —
# in der ersten Zeile der Werkzeugleiste (shared/_blade_toolbar →
# shared/_card_art), das Symbol des Spines steht auf derselben Höhe daneben.
#
# Der Name kommt aus derselben Liste wie in der Hilfe (`hilfe.arten.<art>`),
# die Art aus der Stack-Kennung wie dort (HilfeHelper#hilfe_schluessel) — eine
# Art heißt damit überall gleich. Das Symbol steht hier je Art (wie im Spine
# der jeweiligen Card), damit Verweise auf eine Card es zentral finden.
module CardArtHelper
  CARD_ART_ICONS = {
    "task" => "tasks", "ki" => "knowledge", "topic" => "folder", "topicprops" => "pencil",
    "awaiting" => "waiting", "communication" => "communications", "document" => "file_text",
    "invoice" => "file_text", "invoiceline" => "file_text", "bankledger" => "file_text",
    "src" => "book_open", "inboxitem" => "inbox", "time" => "timer",
    "antwort" => "message_square", "faeden" => "corner_down_right"
  }.freeze

  # Ohne Art-Zeile: Listen nennen sich schon selbst, Hilfe/Einstellungen/PDF
  # sind keine Entitäten.
  OHNE_CARD_ART = %w[list help settings settingssub pdfcard].freeze

  # { name:, icon: } oder nil
  #
  # immoOS #1924 R2 (Hans: „Bei Personen steht ‚Wissenseintrag' als
  # Entitäts-Name"): Eine Wissens-Card nennt ihre Unterart (Person,
  # Organisation, Notiz …) — die Stack-Kennung ist dort nur die UUID, die
  # Unterart gibt die Card mit.
  def card_art(stack_id, ki_typ: nil)
    art = hilfe_schluessel(stack_id).to_s.split(".").first.to_s
    return nil if art.blank? || OHNE_CARD_ART.include?(art.split(":").first)

    if art == "ki" && ki_typ.present?
      name = t("knowledge.item_types.#{ki_typ}", default: "").presence
      return { name: name, icon: KnowledgeIconsHelper::KNOWLEDGE_TYPE_ICONS[ki_typ.to_s] || CARD_ART_ICONS["ki"] } if name
    end

    name = t("hilfe.arten.#{art}", default: "").presence or return nil
    { name: name, icon: CARD_ART_ICONS[art] }
  end
end
