module ApplicationHelper
  # Klassen auf <html>, die der Server aus Cookies rendert — eine Stelle für
  # alle Layouts. Cookie statt localStorage, damit die Wahl Turbo-Morphs
  # übersteht und beim ersten Bild schon gilt (kein Flackern).
  #  - `dark` (#772): Topbar-Schalter, Cookie `theme`.
  #  - `code-umbruch` (#2320): Umbruch-Knopf an Codeblöcken, Cookie `code_wrap`.
  def html_klassen
    [ ("dark" if cookies[:theme] == "dark"),
      ("code-umbruch" if cookies[:code_wrap] == "1") ].compact.join(" ")
  end

  # #2066 (Hans): „für die vierte von acht Antworten: (4/8). So kann man sich
  # besser orientieren, wo im Thread man sich gerade befindet."
  #
  # Die Nummer zählt im GANZEN Verlauf — nicht in dem Ausschnitt, der gerade
  # gezeigt wird. Beide Antwortlisten zeigen nur die letzten zwei offen und
  # klappen die älteren weg, die KI-Liste filtert außerdem nach Markierung
  # (#450). Würde je Ausschnitt gezählt, stünde unter der geöffneten Antwort
  # „(1/2)", und die Nummer sagte das Gegenteil dessen, was sie soll.
  #
  # Darum eine Zuordnung uuid → Nummer aus der vollständigen Liste, und zwar
  # an EINER Stelle für beide Listen und das Partial.
  def antwort_nummern(alle_antworten)
    alle_antworten.each_with_index.to_h { |antwort, i| [antwort.uuid, i + 1] }
  end

  # #602 S3: Sichtbarkeits-Badge — wer sieht dieses Objekt? Leitet sich
  # aus den Topic-Zuordnungen ab: ohne Topic = privat (Ersteller+Admins),
  # ein intern-öffentliches Topic dominiert (alle Nutzer), sonst die
  # Mitglieder der zugeordneten Themen.
  def visibility_badge(record)
    topics = record.respond_to?(:topics) ? record.topics.to_a : [record.topic].compact
    label, title =
      if topics.empty?
        ["privat", "Nur Ersteller und Admins sehen dieses Objekt"]
      elsif topics.any?(&:internal_public?)
        ["intern öffentlich", "Alle internen Nutzer sehen dieses Objekt"]
      else
        ["Mitglieder", "Sichtbar für Mitglieder von: #{topics.map(&:name).join(", ")} (+ Admins)"]
      end
    tag.span "👁 #{label}", title: title,
      class: "inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[11px] "              "bg-slate-100 text-slate-500 whitespace-nowrap shrink-0 cursor-default"
  end

  # #268: Initialen Sidebar-Collapsed-State serverseitig kennen, damit
  # der Render direkt im richtigen Modus erfolgt (kein expand→collapse-
  # Flackern). Der Sidebar-Controller spiegelt die localStorage-
  # Persistenz in dieses Cookie.
  def sidebar_collapsed?
    request&.cookies&.[]("sidebar_collapsed") == "true"
  end

  # #271: Vorliebe-getriebene Data-Attribute fuer den blade-stack-
  # Controller (Card-Default-Breiten und Wheel-Werte). Wird ueber alle
  # blade-stack-Container hinweg via raw-Render hineingegossen, damit
  # nicht jeder Call-Site dieselben sechs Attribute auflisten muss.
  def blade_stack_pref_attrs
    return "" unless current_actor
    widths = current_actor.pref_card_widths
    wheel  = current_actor.pref_wheel
    # #1851: Kartenarten, die den freien Platz nehmen sollen.
    voll   = current_actor.pref_card_full_width
    %{data-blade-stack-card-widths-value='#{ERB::Util.html_escape(widths.to_json)}' } +
      %{data-blade-stack-card-full-width-value='#{ERB::Util.html_escape(voll.to_json)}' } +
      # #1916: Tastenmarken am Rücken (Zahl/Buchstabe je Stapelposition).
      %{data-blade-stack-tastenmarken-value="#{current_actor.pref_stack_tastenmarken}" } +
      %{data-blade-stack-wheel-threshold-value="#{wheel["threshold"]}" } +
      %{data-blade-stack-wheel-lock-ms-value="#{wheel["lock_ms"]}"}
  end

  # Kompakte Alters-Anzeige für Listen-Spalten und Header. Form: "5m",
  # "2h", "3d", "4w" — kommt ohne ActionView::TimeAgo-Locale aus
  # (rails-i18n liefert diese Strings nicht standardmäßig mit, weshalb
  # `time_ago_in_words` mit deutscher Locale "Translation missing"-
  # Fehler wirft). Die Funktion ist hier zentral, damit andere Listen
  # sie auch nutzen können.
  def compact_age(time)
    return "" if time.nil?
    seconds = (Time.current - time).to_i
    return "<1m" if seconds < 60
    return "#{seconds / 60}m"      if seconds < 3_600
    return "#{seconds / 3_600}h"   if seconds < 86_400
    return "#{seconds / 86_400}d"  if seconds < 604_800
    return "#{seconds / 604_800}w" if seconds < 31_536_000
    "#{seconds / 31_536_000}y"
  end

  # blade_kind/blade_id: der Eintrag laesst sich als Card an den Blade-Stack
  # anhaengen (#163 Phase 5a). Bis #1509 hing dafuer ein Plus-Icon an der
  # Zeile; seit den Klick-Modifiern traegt die ZEILE SELBST den Card-Aufruf
  # (siehe sidebar_blade_daten), und das Plus ist entfallen.
  # #1861 (Hans): „Bei einem Themen-Stack wird in der Sidebar nicht das Thema
  # hell hervorgehoben, sondern nav.topics." Der Grund steht in der Zeile
  # darunter: Die Markierung greift auch für Unterseiten
  # (`/topics/schuliq`.start_with?(`/topics`)). Das ist richtig, solange die
  # Unterseite keine eigene Zeile hat — bei Themen hat sie eine, und dann
  # gehört die Markierung dorthin. `genau: true` schaltet die Präfix-Regel ab.
  def sidebar_link(label, path, icon_name = nil, blade_kind: nil, blade_id: nil,
                   reset_stack_id: nil, genau: false)
    active = current_page?(path) ||
             (!genau && path != "/" && request.path.start_with?(path.split("?").first.to_s))
    # Icon sitzt in einer fixen w-5-Spalte und bleibt damit beim
    # Collapse exakt in derselben horizontalen Position. min-h-7 hält
    # die Reihe-Höhe konstant — sonst schrumpft die Höhe, wenn der
    # Label-Span hidden ist, und die Icons rücken vertikal zusammen.
    #
    # #1496 (aus immoos #1343 uebernommen, Farbe angepasst): Die aktive Zeile
    # war `bg-slate-800` auf `bg-slate-900` — ein Helligkeitsschritt, den man
    # suchen muss. Jetzt ein HELLER Streifen ueber die volle Leistenbreite mit
    # dunkler Schrift.
    #
    # Die Farbe ist nicht die des Forks (`slate-100`), sondern `slate-50`:
    # genau der Grund, auf dem der Kartenstapel liegt (`body.bg-slate-50`).
    # Hans: „Die Farbe so anpassen, dass sie dem Hintergrund entspricht, der
    # einmal um den Stack herum sichtbar ist." Die Zeile in der Leiste und die
    # Flaeche um die Karten sind damit dieselbe Flaeche — der Eintrag gehoert
    # sichtbar zu dem, was rechts davon offen ist.
    #
    # `rounded-none` laesst den Streifen bis an beide Kanten laufen; das
    # Padding bleibt `px-2`, damit die Icon-Spalte zwischen aktiver und
    # inaktiver Zeile auf DERSELBEN x-Position steht und beim Wechsel nicht
    # springt. `hover:bg-slate-50` schaltet die dunkle Hover-Farbe im aktiven
    # Zustand stumm — sonst wuerde die helle Zeile beim Darueberfahren kurz
    # schwarz.
    #
    # Der Hover ist ebenfalls heller (`slate-700` statt `slate-800`). Er lag
    # bei Eintraegen mit „+" an der Umhuellung statt am Link, sonst hoerte er
    # mitten in der Zeile auf; seit #1509 gibt es kein Plus mehr, und der
    # Link ist die ganze Zeile.
    hover  = "hover:bg-slate-700"
    base   = "flex items-center gap-2 px-2 py-1 min-h-7"
    # #1509: Bis zum Ausbau des Plus lag der Link in einer Umhuellung und
    # brauchte `flex-1`. Jetzt IST der Link die Zeile.
    link_klass = base
    aktiv_klassen = "bg-slate-50 text-slate-900 font-medium rounded-none hover:bg-slate-50"
    klass  = active ? "#{link_klass} #{aktiv_klassen}" : "#{link_klass} #{hover}"
    icon_slot = content_tag(:span,
      icon_name ? icon(icon_name) : "".html_safe,
      class: "w-5 flex items-center justify-center shrink-0")
    # #154: Klick collapsed die hover-expandierte Desktop-Sidebar und
    # schließt das Mobile-Hamburger-Overlay.
    link_data = { action: "click->sidebar#hoverCollapse click->mobile-nav#close" }
    # #434 (Hans, 2026-06-01): Klick auf diese Liste, wenn sie das ERSTE Blade
    # des aktuellen Stacks ist -> Stack zuruecksetzen (Snapshot + frischer
    # Trail). Der blade-stack-Controller faengt den Klick ueber dieses
    # data-Attribut ab (capture-Phase); sonst normale Navigation. Fuer
    # list-Blades automatisch list:<id>, sonst explizit ueber reset_stack_id.
    reset_id = reset_stack_id || ("list:#{blade_id}" if blade_kind == "list" && blade_id)
    link_data[:"stack-reset-id"] = reset_id if reset_id
    link_data = sidebar_blade_daten(blade_kind, blade_id, link_data) if blade_kind && blade_id
    # #856 (immoOS): Label nur auf Desktop (md+) ausblenden, wenn collapsed —
    # die Icon-Rail gibt es nur ab md (die w-9-Breite ist md:-guarded). Auf
    # Mobile ist die Sidebar immer ein w-60-Overlay, dort sollen die
    # Bezeichnungen IMMER sichtbar sein (sonst leere Icon-Spalte trotz voller
    # Breite). Gleiche md:-Logik wie an den Breiten-Klassen der Aside.
    link_to(path, class: klass, title: label, data: link_data) do
      safe_join([
        icon_slot,
        content_tag(:span, label, class: "truncate group-data-[collapsed=true]/sidebar:md:hidden")
      ])
    end
  end

  # #1509 (Hans): „Mit den Tastatur-Modifiern haben sich die Plus-Zeichen in den
  # Listen eigentlich erledigt … die Plus-Zeichen bitte überall entfernen."
  # Nachtrag: „Dann die Modifier für den Mausklick auf die Sidebar übertragen."
  #
  # Damit gilt in der Seitenleiste dieselbe Regel wie an jeder Card-Zeile:
  #
  #   Umschalt+Klick       ergänzt rechts neben der aktiven Card
  #   Umschalt+Alt+Klick   ergänzt links daneben
  #   Alt+Klick            hängt ans Stapel-Ende
  #
  # NUR mit Modifier. Ein schlichter Klick navigiert weiter zur Seite, wie die
  # Seitenleiste es immer getan hat — sie ist eine Navigations-Liste, kein
  # Kartenstapel. Das erledigt `nur-modifier-value` im blade-link-Controller.
  #
  # Eine Stelle für alle vier Zeilen-Arten (dieser Helper, Themen-Zeile,
  # „zuletzt geöffnet", Wartend): Die Regel soll nicht viermal leicht
  # unterschiedlich dastehen.
  def sidebar_blade_daten(kind, id, daten = {})
    daten = daten.dup
    daten[:controller]                       = [daten[:controller], "blade-link"].compact.join(" ")
    daten[:"blade-link-kind-value"]          = kind
    daten[:"blade-link-id-value"]            = id
    daten[:"blade-link-nur-modifier-value"]  = true
    aktion = daten[:action].presence
    # #1992 V2: `vorbereiten` schreibt den gemerkten Stapel schon beim Zeigen
    # in die Adresse — damit holt Turbos Vorab-Laden (Hover) die richtige
    # Seite. Der Klick-Weg bleibt als Netz darunter: Wer per Tastatur oder
    # Finger kommt, hat nie gehovert.
    daten[:action] = ["pointerenter->blade-link#vorbereiten",
                      "focus->blade-link#vorbereiten",
                      "click->blade-link#append", aktion].compact.join(" ")
    daten
  end

  # #1974 (Hans): Wohin zeigt die Zeile einer Zuletzt-geöffnet-Liste? Titel,
  # Adresse und die Card-Art für den Stapel. Themen haben ihre eigene Zeile
  # (#435), hier stehen die übrigen Arten.
  #
  # Die Card-Arten sind dieselben Kennungen, die der Stapel kennt
  # (lib/blade_stack_routes) — eine zweite Tabelle wäre die Fehlerklasse aus
  # #563. Eine unbekannte Art fällt auf einen gewöhnlichen Link zurück, statt
  # die Leiste zu zerreißen.
  def sidebar_recent_ziel(eintrag)
    case eintrag
    when Task
      # #2842 (aus immoOS #2390 übernommen; Hans: „Stattdessen soll er direkt
      # mit der Aufgabe starten; die Liste brauche ich nicht."): Der
      # Aufgaben-Pfad rendert die Aufgabenliste davor — deshalb steht nur die
      # Card in der Adresse. Greift, wo die Zeile als echter Link folgt
      # (Seite ohne Stapel, neuer Tab).
      { titel: eintrag.title.to_s, pfad: dashboard_path(stack: "task:#{eintrag.id}"), kind: "task", id: eintrag.id }
    when KnowledgeItem
      { titel: eintrag.title.to_s, pfad: knowledge_item_path(eintrag.uuid), kind: "ki", id: eintrag.uuid }
    when Source
      { titel: eintrag.title.presence || eintrag.slug.to_s, pfad: source_path(eintrag.slug),
        kind: "source", id: eintrag.slug }
    when Awaiting
      { titel: eintrag.title.to_s, pfad: awaiting_path(eintrag), kind: "awaiting", id: eintrag.id }
    else
      { titel: eintrag.try(:title).to_s.presence || eintrag.to_s, pfad: "#", kind: nil, id: nil }
    end
  end

  # #846: Anzeige-Label je Sidebar-Eintrag-ID. Einzige Label-Quelle —
  # sowohl der Sidebar-Render (sidebar_item) als auch der Vorlieben-Editor
  # nutzen sie, damit die Bezeichnungen konsistent bleiben.
  SIDEBAR_ITEM_LABEL_KEYS = {
    "dashboard"      => "nav.dashboard",
    "pinned"         => "shared.sidebar.pinned",
    "history"        => "shared.sidebar.history",
    "recent_topics"  => "shared.sidebar.recently_opened",
    "topics"         => "nav.topics",
    "inbox"          => "shared.sidebar.inbox",
    "tasks"          => "nav.tasks",
    "trash"          => "shared.sidebar.trash",
    "awaitings"      => "nav.waiting",
    "communications" => "nav.communications",
    "knowledge"      => "nav.knowledge",
    "persons"        => "nav.contacts",
    "times"          => "shared.sidebar.times",
    "calendar"       => "shared.sidebar.calendar",
    "documents"      => "shared.sidebar.documents",
    "invoices"       => "shared.sidebar.invoices",
    "sources"        => "shared.sidebar.sources",
    "docs"           => "shared.sidebar.docs",
    "tags"           => "shared.sidebar.tags"
  }.freeze

  def sidebar_item_label(id)
    key = SIDEBAR_ITEM_LABEL_KEYS[id.to_s]
    key ? t(key) : id.to_s
  end

  # id => Label-Map fuer den JS-Editor (Reset-Button baut die Listen neu auf).
  def sidebar_item_labels
    SIDEBAR_ITEM_LABEL_KEYS.keys.index_with { |id| sidebar_item_label(id) }
  end

  # #846: Lucide-Icon je Sidebar-Eintrag-ID. Einzige Icon-Quelle — sowohl der
  # Sidebar-Render (sidebar_item) als auch der Vorlieben-Editor nutzen sie.
  SIDEBAR_ITEM_ICONS = {
    "dashboard"      => "gauge",
    "pinned"         => "pin",
    "history"        => "history",
    "recent_topics"  => "clock",
    "topics"         => "folder",
    "inbox"          => "inbox",
    "tasks"          => "tasks",
    "trash"          => "trash",
    "awaitings"      => "waiting",
    "communications" => "communications",
    "knowledge"      => "knowledge",
    "persons"        => "users",
    "times"          => "timer",
    "calendar"       => "calendar",
    "documents"      => "file_text",
    "invoices"       => "banknote",
    "sources"        => "quote",
    "docs"           => "manual",
    "tags"           => "tag"
  }.freeze

  # #2625: Icons, die das Browsertab-Icon zeigen kann (lib/tab_icon.js nennt
  # sie; fehlt eine Vorlage, bleibt das App-Icon).
  TAB_ICONS = (SIDEBAR_ITEM_ICONS.values + %w[gear search manual]).uniq.freeze

  def sidebar_item_icon(id)
    SIDEBAR_ITEM_ICONS[id.to_s]
  end

  # id => gerendertes Icon-SVG fuer den JS-Editor (Reset baut die Chips neu auf).
  def sidebar_item_icons_svg
    SIDEBAR_ITEM_ICONS.keys.index_with { |id| icon(sidebar_item_icon(id), size: "w-4 h-4") }
  end

  # #1109: Label + Icon je anpassbarem Topbar-Element — gleiche Rolle wie
  # die SIDEBAR_ITEM_*-Konstanten oben (einzige Quelle fuer Topbar-Render
  # und Vorlieben-Editor).
  TOPBAR_ITEM_LABEL_KEYS = {
    "quick_task"     => "preferences.topbar_items.quick_task",
    "quick_awaiting" => "preferences.topbar_items.quick_awaiting",
    "quick_ki"       => "preferences.topbar_items.quick_ki",
    "quick_person"   => "preferences.topbar_items.quick_person",
    "quick_inbox"    => "preferences.topbar_items.quick_inbox",
    "timer"          => "preferences.topbar_items.timer",
    "theme"          => "preferences.topbar_items.theme",
    "shortcuts"      => "preferences.topbar_items.shortcuts",
    "inspector"      => "preferences.topbar_items.inspector",
    "diagnostic"     => "preferences.topbar_items.diagnostic"
  }.freeze

  TOPBAR_ITEM_ICONS = {
    "quick_task"     => "tasks",
    "quick_awaiting" => "waiting",
    "quick_ki"       => "knowledge",
    "quick_person"   => "user",
    "quick_inbox"    => "inbox",
    "timer"          => "timer",
    "theme"          => "moon",
    "shortcuts"      => "keyboard",
    "inspector"      => "locate",
    "diagnostic"     => "info"
  }.freeze

  def topbar_item_label(id)
    key = TOPBAR_ITEM_LABEL_KEYS[id.to_s]
    key ? t(key) : id.to_s
  end

  def topbar_item_labels
    TOPBAR_ITEM_LABEL_KEYS.keys.index_with { |id| topbar_item_label(id) }
  end

  def topbar_item_icon(id)
    TOPBAR_ITEM_ICONS[id.to_s]
  end

  def topbar_item_icons_svg
    TOPBAR_ITEM_ICONS.keys.index_with { |id| icon(topbar_item_icon(id), size: "w-4 h-4") }
  end

  # #846: Einen Sidebar-Eintrag nach seiner ID rendern. Zentrale Registry,
  # damit Bereichszuordnung + Reihenfolge aus den Vorlieben (pref_sidebar_layout)
  # getrieben werden koennen. Unbekannte IDs => "" (robust gegen alte Layouts).
  def sidebar_item(id)
    # #1974: eine frei angelegte Zuletzt-geöffnet-Liste — Art und Länge stehen
    # in den Vorlieben, der Rest ist für die Leiste ein Eintrag wie jeder andere.
    if ActorPreferences.sidebar_recent_id?(id)
      token = ActorPreferences.sidebar_recent_token(id)
      return "" unless current_actor&.pref_sidebar_recent_lists&.dig(token)

      # #2846 (aus immoOS #1977 R1): im Frame, damit der view-tracker die Liste nachladen kann.
      return render("shared/sidebar_recent_frame", token: token)
    end

    zeile = sidebar_item_zeile(id)
    # #2962: Einträge mit Aufruf-Stempeln bekommen das Untermenü „zuletzt geöffnet".
    return zeile unless current_actor && ZuletztGeoeffnet::LEISTE.key?(id.to_s) && zeile.present?

    render "shared/sidebar_untermenue", eintrag: id.to_s, zeile: zeile
  end

  def sidebar_item_zeile(id)
    ic = sidebar_item_icon(id)
    path = sidebar_item_path(id)
    case id.to_s
    when "dashboard"
      sidebar_link sidebar_item_label(id), path, ic, reset_stack_id: "list:dashboard"
    when "pinned"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "pinned"
    when "history"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "history"
    when "recent_topics"
      render "shared/sidebar_recent_topics"
    when "topics"
      # #1861: Steht das offene Thema als eigene Zeile in der Leiste, gehört
      # die Markierung dorthin — sonst bleibt sie hier, damit bei einem
      # Themen-Stack nicht gar nichts markiert ist.
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "topics",
                   genau: aktives_thema_in_leiste?
    when "inbox"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "inbox_items"
    when "tasks"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "tasks"
    when "trash"
      sidebar_link sidebar_item_label(id), path, ic
    when "awaitings"
      render "shared/sidebar_awaitings"
    when "communications"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "communications"
    when "knowledge"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "knowledge_items"
    when "persons"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "persons"
    when "times"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "time_entries"
    when "calendar"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "calendar"
    when "documents"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "documents"
    when "invoices"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "invoices"
    when "sources"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "sources"
    when "docs"
      sidebar_link sidebar_item_label(id), path, ic
    when "tags"
      sidebar_link sidebar_item_label(id), path, ic, blade_kind: "list", blade_id: "tags"
    else
      "".html_safe
    end
  end

  # #1861: Hat das gerade offene Thema eine eigene Zeile in der Leiste?
  #
  # Nur dann darf der Eintrag „Themen" seine Markierung abgeben — sonst wäre
  # bei einem Themen-Stack nichts markiert. Die Zeilen kommen heute allein aus
  # „Zuletzt geöffnet"; steht der Eintrag nicht im Layout oder ist seine Anzahl
  # auf null gestellt, gibt es keine.
  #
  # Die Themenliste wird im Partial ohnehin geladen — hier gemerkt, damit die
  # Abfrage pro Aufruf nur einmal läuft.
  def aktives_thema_in_leiste?
    return @aktives_thema_in_leiste if defined?(@aktives_thema_in_leiste)

    @aktives_thema_in_leiste = begin
      slug = params[:slug].presence
      if slug.nil? || current_actor.nil?
        false
      else
        layout = current_actor.pref_sidebar_layout
        zeilen = (layout["pinned"].to_a + layout["scroll"].to_a)
        anzahl = current_actor.pref_sidebar_recent_topics_count.to_i
        if !zeilen.include?("recent_topics") || anzahl.zero?
          false
        else
          Topic.recently_opened_for(current_actor, limit: anzahl).any? { |t| t.slug == slug }
        end
      end
    end
  end

  # #1582: Ziel-Seite eines Seitenleisten-Eintrags — einmal hier, damit die
  # Leiste und die Startseiten-Vorliebe dieselbe Tabelle nutzen. nil für
  # Einträge ohne eigene Seite („Zuletzt geöffnet") und unbekannte IDs.
  def sidebar_item_path(id)
    case id.to_s
    when "dashboard"      then dashboard_path
    when "pinned"         then pinned_path
    when "history"        then history_path
    when "topics"         then topics_path
    when "inbox"          then inbox_items_path
    when "tasks"          then tasks_path
    when "trash"          then trash_tasks_path
    when "awaitings"      then awaitings_path
    when "communications" then communications_path
    when "knowledge"      then knowledge_items_path
    when "persons"        then knowledge_items_path(stack: "list:persons")
    when "times"          then time_entries_path
    when "calendar"       then calendar_path
    when "documents"      then documents_path
    when "invoices"       then invoices_path
    when "sources"        then sources_path
    when "docs"           then knowledge_items_path(item_type: "doc")
    when "tags"           then tags_path
    end
  end

  # #1582: Wohin der Programmstart führt (`/` und der Login ohne Deep-Link).
  # Das Dashboard bleibt der Standard; „leer" ist die Dashboard-Seite ohne
  # Card und ohne Wiederherstellen des letzten Stacks.
  def start_stack_path(actor)
    case (id = actor.pref_start_stack)
    when ActorPreferences::START_STACK_DEFAULT then dashboard_path
    when ActorPreferences::START_STACK_EMPTY   then dashboard_path(start: DashboardController::START_EMPTY)
    else sidebar_item_path(id) || dashboard_path
    end
  end

  # #1612: Einträge eines Sidebar-Bereichs, gegliedert nach Überschriften —
  # [[nil, [ids vor der ersten Überschrift]], ["heading:…", [ids]], …].
  # Eine Gruppe endet an der nächsten Überschrift oder am Ende des Bereichs.
  def sidebar_groups(ids)
    ids.each_with_object([[nil, []]]) do |id, gruppen|
      if ActorPreferences.sidebar_heading_id?(id)
        gruppen << [id, []]
      else
        gruppen.last[1] << id
      end
    end.reject { |heading, items| heading.nil? && items.empty? }
  end

  # Rendert ein Lucide-Icon. Die Partials in app/views/shared/icons/
  # enthalten NUR den inneren SVG-Inhalt (Pfade); der Helper baut die
  # einheitliche `<svg>`-Hülle drumherum — so steckt stroke-width und
  # Geometrie an genau einer Stelle.
  #
  #   icon "inbox"
  #   icon "chevron_right", size: "w-3.5 h-3.5", class: "transition-transform"
  #   icon "pencil", size: "w-4 h-4", stroke: 2
  # #417 (Hans, 2026-05-30): Tag-zu-Icon-Mapping. Setting-Key
  # `tag_icons` haelt eine JSON-Map {tag-name → lucide-icon-name}.
  # `tag_icon("idee")` gibt "lightbulb" zurueck oder nil, wenn kein
  # Mapping. `tag_icons_map` cached die geparste Map pro Request.
  def tag_icons_map
    @tag_icons_map ||= begin
      raw = Setting.get("tag_icons", default: "{}")
      JSON.parse(raw)
    rescue JSON::ParserError
      {}
    end
  end

  def tag_icon(tag_name)
    tag_icons_map[tag_name.to_s]
  end

  # #428 Phase 4 (Hans, 2026-05-31): Tag-Metadaten (Farbe/Beschreibung) aus
  # der zentralen Tag-Registry, pro Request gecached.
  TAG_PALETTE = %w[slate amber rose emerald sky violet].freeze

  def tag_meta_map
    @tag_meta_map ||= Tag.pluck(:name, :color, :description)
                         .to_h { |n, c, d| [n, { color: c, description: d }] }
  end

  def tag_description(tag_name)
    tag_meta_map.dig(tag_name.to_s, :description)
  end

  # Tailwind-Klassen (bg + text) fuer die Chip-Farbe eines Tags. Default
  # slate, wenn keine Farbe gesetzt.
  def tag_color_classes(tag_name)
    case tag_meta_map.dig(tag_name.to_s, :color)
    when "amber"   then "bg-amber-100 text-amber-800"
    when "rose"    then "bg-rose-100 text-rose-800"
    when "emerald" then "bg-emerald-100 text-emerald-800"
    when "sky"     then "bg-sky-100 text-sky-800"
    when "violet"  then "bg-violet-100 text-violet-800"
    else "bg-slate-100 text-slate-700"
    end
  end

  # Rendert ein Tag-Icon, wenn ein Mapping existiert UND das passende
  # Icon-Partial (`app/views/shared/icons/_<name>.html.erb`) vorhanden ist.
  # Sonst nil → Caller kann via `||` fallback rendern.
  def tag_icon_html(tag_name, **opts)
    name = tag_icon(tag_name)
    return nil unless name
    return nil unless lookup_context.template_exists?("shared/icons/_#{name}")
    icon(name, **opts)
  end

  # #705 (Hans): srcdoc-Inhalt für den HTML-Artefakt-iframe. Stellt dem
  # User-HTML ein kleines Resize-Skript voran, das die Inhaltshöhe an den
  # Parent postet (html-artifact-Controller setzt die iframe-Höhe). Das
  # eigentliche HTML bleibt unangetastet. Läuft im sandboxed iframe.
  def html_artifact_srcdoc(body)
    # #705 R2 (Hans): document.body (inhaltsgetrieben, NICHT an die iframe-
    # Höhe gekoppelt) messen + beobachten — sonst Feedback-Loop (iframe-Höhe
    # → documentElement.scrollHeight → iframe-Höhe → … wächst endlos).
    # Body-Zugriff bis DOMContentLoaded aufschieben — das Skript läuft am
    # Dokumentanfang, document.body existiert da noch nicht (sonst Throw).
    resize = '<script>(function(){function p(){try{if(!document.body)return;' \
             'parent.postMessage({__htmlArtifact:true,height:Math.max(' \
             'document.body.scrollHeight,document.body.offsetHeight)},"*")}catch(e){}}' \
             'function init(){if(window.ResizeObserver){new ResizeObserver(p).observe(document.body)}p()}' \
             'if(document.body){init()}else{document.addEventListener("DOMContentLoaded",init)}' \
             'window.addEventListener("load",p);setTimeout(p,400)})();</script>'
    resize + body.to_s
  end

  # #1669: Ein Symbol, das zu einem BEDIENELEMENT gehört — nicht bloß ein Bild.
  # Der Schlüssel steht im Katalog UiElemente.
  #
  # `data-ui-icon` macht das Element im Beschriftungs-Modus (#704) aufsammelbar.
  def ui_icon(schluessel, size: "w-5 h-5", stroke: 1.5, **html_options)
    eintrag = UiElemente[schluessel] or raise ArgumentError, "unbekanntes Bedienelement: #{schluessel}"

    icon(eintrag[:icon], size: size, stroke: stroke,
         **html_options.merge("data-ui-icon": schluessel.to_s))
  end

  # #1669 (Hans in immoOS #1664): „Könnte die Registrierung im Katalog nicht
  # technische Voraussetzung für das Einfügen eines Buttons sein?" — Genau das
  # ist dieser Helfer. Ein Knopf, der keinen Namen trägt, entsteht nur mit
  # Kennung:
  #
  #   <%= ui_button :ki_anlegen, action: "click->x#y" %>
  #   <%= ui_button :zeile_entfernen, tag: :summary, class: "…" %>
  #
  # Symbol UND Beschriftung kommen aus dem Katalog — Tooltip und aria-label
  # müssen nicht mehr von Hand gesetzt (und vergessen) werden. `data-ui-icon`
  # sitzt am KNOPF, nicht am Symbol: Der Zeiger hebt dann die Fläche hervor,
  # die man anklickt, und die Kennung steht einmal statt zweimal.
  #
  # Unbekannte Kennung: Fehler in Entwicklung und Test (kann nicht ausgeliefert
  # werden), in der Produktion nur eine Meldung im Protokoll — eine Card, die
  # wegen eines fehlenden Katalogeintrags gar nicht mehr aufgeht, wäre der
  # schlechtere Tausch.
  def ui_button(schluessel, tag: :button, size: "w-5 h-5", stroke: 1.5, **html_options, &block)
    eintrag, attrs, beschriftung = ui_element!(schluessel, html_options)
    attrs[:type] = "button" if tag.to_sym == :button && !attrs.key?(:type)

    content_tag(tag, ui_inhalt(eintrag, beschriftung, size, stroke, &block), attrs)
  end

  # #1672 (Hans): „Es wäre einfach gut und richtig, alles gleich zu behandeln;
  # damit man nicht jedes Mal zu überlegen braucht."
  #
  # Die drei Helfer unten sind DERSELBE Katalog für die übrigen Bauformen. Die
  # Bauformen werden dabei ausdrücklich NICHT verschmolzen — sie unterscheiden
  # sich darin, ob und wie beim Klick eine Anfrage rausgeht, und das will man
  # sehen (#1669):
  #
  #   ui_button     <button>/<summary>  — gar keine Anfrage, nur im Browser
  #   ui_button_to  button_to           — ändert etwas (eigenes Formular, CSRF)
  #   ui_link       link_to             — ruft eine Seite auf, verlinkbar
  #
  # Ein Knopf zum Absenden eines Formulars braucht KEINEN eigenen Helfer:
  # `ui_button :kennung, type: :submit, form: "…"` ist genau das, und ein
  # vierter Eingang wäre nur ein zweiter Name für dieselbe Sache.

  # Ein Knopf, der etwas ändert — mit eigenem Formular (Rails baut es).
  def ui_button_to(schluessel, url, size: "w-5 h-5", stroke: 1.5, **html_options, &block)
    eintrag, attrs, beschriftung = ui_element!(schluessel, html_options)
    inhalt = ui_inhalt(eintrag, beschriftung, size, stroke, &block)

    button_to(url, attrs) { inhalt }
  end

  # #2844 (aus immoOS #1981 R1 übernommen; Hans: „Bitte im Falle von
  # angewandten Filtern das Icon orange und gefüllt anzeigen, damit auf den
  # ersten Blick klar ist, dass ein Filter anliegt."). Eine Stelle für alle
  # Filter-Knöpfe — Listen-Werkzeugleiste, Belege, Dokumente.
  def filter_symbol_klasse(aktiv)
    aktiv ? "text-orange-500 [&_svg]:fill-current" : "text-slate-500"
  end

  # Ein Link, der wie ein Bedienelement auftritt (Seitenaufruf, verlinkbar).
  def ui_link(schluessel, url, size: "w-5 h-5", stroke: 1.5, **html_options, &block)
    eintrag, attrs, beschriftung = ui_element!(schluessel, html_options)

    link_to(url, attrs) { ui_inhalt(eintrag, beschriftung, size, stroke, &block) }
  end

  # Katalog-Eintrag + die gemeinsamen Attribute. Nur fuer die drei Helfer oben. Unbekannte Kennung: Fehler in
  # Entwicklung und Test (kann nicht ausgeliefert werden), in der Produktion nur
  # eine Meldung im Protokoll — eine Card, die wegen eines fehlenden Eintrags
  # gar nicht mehr aufgeht, wäre der schlechtere Tausch.
  def ui_element!(schluessel, html_options)
    eintrag = UiElemente[schluessel]
    unless eintrag
      unless Rails.env.production?
        raise UiElemente::Unbekannt,
              "Bedienelement #{schluessel} steht in keinem Katalog (config/ui_elemente*.yml)"
      end

      Rails.logger.error("[ui_button] unbekanntes Bedienelement: #{schluessel}")
      eintrag = { icon: "help_circle", label: nil }
    end

    beschriftung = html_options.delete(:title).presence ||
                   (eintrag[:label].present? ? t(eintrag[:label], default: schluessel.to_s) : schluessel.to_s)
    attrs = {
      title: beschriftung,
      "aria-label": html_options.delete(:"aria-label").presence || beschriftung,
      "data-ui-icon": schluessel.to_s
    }.merge(html_options)

    [eintrag, attrs, beschriftung]
  end

  # Was im Bedienelement steht. Ein Eintrag OHNE Symbol trägt seinen Namen als
  # Text — so kommen auch die beschrifteten Befehle in denselben Katalog, ohne
  # dass man ihnen ein Symbol andichten müsste.
  def ui_inhalt(eintrag, beschriftung, size, stroke, &block)
    return capture(&block) if block
    return icon(eintrag[:icon], size: size, stroke: stroke) if eintrag[:icon].present?

    beschriftung
  end

  def icon(name, size: "w-5 h-5", stroke: 1.5, **html_options)
    extra_class = html_options.delete(:class)
    classes     = [size, extra_class].compact.join(" ").strip
    attrs = {
      xmlns:            "http://www.w3.org/2000/svg",
      viewBox:          "0 0 24 24",
      fill:             "none",
      stroke:           "currentColor",
      "stroke-width":   stroke,
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      class:            classes,
      "aria-hidden":    "true",
      # #1677 (aus immoOS #1658): der Bild-Name am Symbol — Ziel für `:icon:name:`
      # aus einem Hilfetext und Quelle für den Beschriftungs-Modus.
      "data-icon":      name.to_s
    }.merge(html_options)
    inner = render("shared/icons/#{name}")
    content_tag(:svg, inner, attrs)
  end

  # #1027: Compose-URL für „E-Mail schreiben" — je nach Actor-Vorliebe
  # Gmail-Compose im Browser (#723-Verhalten) oder mailto: für den
  # Standard-Mail-Client (Nutzer ohne Gmail).
  def mail_compose_url(to, subject: nil, body: nil)
    if current_actor&.pref_mail_compose_target == "gmail"
      params = { view: "cm", fs: 1, to: to }
      params[:su]   = subject if subject.present?
      params[:body] = body    if body.present?
      "https://mail.google.com/mail/?#{params.to_query}"
    else
      query = {}
      query[:subject] = subject if subject.present?
      query[:body]    = body    if body.present?
      url = "mailto:#{ERB::Util.url_encode(to.to_s)}"
      url += "?#{query.map { |k, v| "#{k}=#{ERB::Util.url_encode(v)}" }.join('&')}" if query.any?
      url
    end
  end

  # #1036: E-Mail-Vorlagen fürs Compose-Popover — vorlage:email-KIs, pro
  # Empfänger fertig gemergt ({{name}}/{{email}}/{{datum}}; Unaufgelöstes
  # bleibt literal stehen, gleiches Prinzip wie bei Dokumenten). Konvention:
  # erste Zeile "Betreff: …" wird zum Betreff, der Rest zum Text.
  # Memoized pro Request (Templates), Merge pro Kontaktpunkt.
  def mail_compose_templates(recipient_title:, email:)
    @_mail_compose_templates ||= KnowledgeItem.visible_to(current_actor)
                                              .templates_for("email").to_a
    ctx = {
      "name"  => recipient_title,
      "email" => email,
      "datum" => I18n.l(Date.current, format: :long)
    }.compact
    @_mail_compose_templates.map do |tpl|
      raw = tpl.body.to_s
      first, rest = raw.split("\n", 2)
      if first.to_s.strip =~ /\Abetreff:\s*(.+)\z/i
        subject, body = Regexp.last_match(1), rest.to_s.lstrip
      else
        subject, body = "", raw
      end
      { uuid: tpl.uuid, title: tpl.title,
        subject: TemplateMerge.merge(subject, ctx),
        body: TemplateMerge.merge(body, ctx) }
    end
  end

  # Memoized pro Request: Org-Titel für das datalist-Autocomplete im
  # #533 1d: Minuten → „1:23 h" / „45 min".
  # #1025 (aus immoos übernommen, #1057): data-Attribute für einen Klick, der
  # ein PDF als Stack-Card öffnet (statt Browser-Tab). path = same-origin
  # PDF-Endpunkt; title optional. Aufrufer ergänzen selbst stopPropagation,
  # wenn der Button in einer klickbaren blade-link-Zeile sitzt.
  def pdf_card_data(path, title: nil)
    payload = Base64.urlsafe_encode64([path, title].compact.join("\n"), padding: false)
    { controller: "blade-link", "blade-link-kind-value": "pdfcard",
      "blade-link-id-value": payload, action: "click->blade-link#append" }
  end

  def format_minutes(mins)
    mins = mins.to_i
    h, m = mins.divmod(60)
    h.positive? ? "#{h}:#{format('%02d', m)} h" : "#{m} min"
  end

  # Kurzes Label des Inhaltsbezugs einer Zeitbuchung (Aufgabe/KI/Kommunikation).
  def time_entry_subject_label(entry)
    s = entry.subject
    return nil unless s
    case entry.subject_type
    when "Task"          then "##{s.id} #{s.title}"
    when "KnowledgeItem" then (s.display_label || s.title)
    when "Communication" then (s.try(:subject) || s.try(:title) || "Kommunikation")
    end
  end

  # Affiliations-Editor. Vorher wurde die Query pro Card neu gefeuert
  # (Stack-Mode mit N Persons → N×SELECT title FROM knowledge_items).
  def org_titles_for_datalist
    @org_titles_for_datalist ||=
      # #1677: visible_to — die Liste steht in JEDER Personen-/Org-Card und
      # verriet sonst jedem Mitglied die Namen aller Organisationen.
      KnowledgeItem.visible_to(current_actor).organizations.order(:title).pluck(:title)
  end

  # #756 (Hans, 2026-06-23): viewport_frame_data entfernt — die Element-
  # Listen öffnen ihr Detail jetzt durchweg als Blade-Card im Stack
  # (blade-link), niemand nutzt den viewport-frame-Pfad mehr.

  # Freundliche Einzeiler für einen AuditLog-Eintrag an einer Task.
  # Beispiel: "Hans hat Status auf erledigt gesetzt"
  def audit_log_summary(log)
    actor_name = log.actor&.name || "Jemand"
    changes   = log.changes_data || {}

    case log.action
    when "created"
      "#{actor_name} hat die Aufgabe angelegt"
    when "destroyed"
      "#{actor_name} hat die Aufgabe gelöscht"
    when "updated"
      parts = changes.map do |attr, (from, to)|
        case attr
        when "status"
          "Status → #{t("tasks.status.#{to}", default: to.to_s)}"
        when "priority"
          "Priorität → #{t("tasks.priority.#{to}", default: to.to_s)}"
        when "assignee_id"
          who = to ? (Actor.find_by(id: to)&.name || "—") : "—"
          "Zugewiesen an → #{who}"
        when "due_date"
          "Fällig am → #{to || '—'}"
        when "follow_up_at"
          "Nachfassen am → #{to || '—'}"
        when "title"
          "Titel geändert"
        when "waiting_for"
          "Wartegrund geändert"
        when "published_at"
          # #411 Iter 2 (Hans, 2026-05-30): from→to-Uebergang als
          # Veroeffentlicht / Pausiert renderieren.
          to.nil? ? "Pausiert (Entwurf)" : "Veröffentlicht"
        else
          "#{attr} geändert"
        end
      end
      "#{actor_name}: #{parts.join(', ')}"
    else
      "#{actor_name}: #{log.action}"
    end
  end

  # Default-Prompt für die Chat-Sicherung. Editierbar via Setting
  # "chat_import_prompt" — gespeicherter Wert hat Vorrang. Wikilinks
  # bewusst NICHT erwähnt: der Chat kennt die anderen Knowledge-Items
  # nicht — Querverlinkung ist Aufgabe eines internen Agents später.
  #
  # #307 (Hans, 2026-05-23): Volltext-Dump statt Zusammenfassung,
  # plus Start- und End-Zeitstempel der Unterhaltung. Versionierung
  # ist im Inbox-Workflow ausgebaut — der Match-Key-Passus entfällt.
  CHAT_IMPORT_PROMPT_DEFAULT = <<~PROMPT.freeze
    Bitte schreibe den GESAMTEN bisherigen Chat als Markdown-Datei im
    folgenden Format. Antworte nur mit dem Markdown-Inhalt, kein
    Drumherum.

    ---
    title: <Titel dieses Chats, EXAKT wie er in der Chat-UI oben steht — denk dir nichts aus, übernimm wörtlich>
    type: note
    source_type: ai_conversation
    source_url: <URL dieses Chats, falls einsehbar>
    started_at: <ISO-8601-Datum/Uhrzeit der ERSTEN Nachricht in diesem Chat, so genau wie Du sie kennst>
    ended_at: <ISO-8601-Datum/Uhrzeit der LETZTEN Nachricht (= jetzt)>
    tags: [chat, <ggf. weitere Inhalts-Schlagworte — KEINE Themen/Projekte, einfach Begriffe>]
    ---

    # <gleicher Titel wie title oben>

    ## Verlauf

    <Vollständige Wiedergabe der Unterhaltung. Pro Nachricht ein Block:

      ### User (<Zeitstempel ISO-8601, soweit bekannt — sonst "—">)
      <Nachricht des Users wörtlich>

      ### Assistant (<Zeitstempel oder "—">)
      <Antwort des Assistant wörtlich>

    Reihenfolge wie im Chat. Keine Zusammenfassung, keine Kürzungen,
    keine Auslassungen. Code-Blöcke und Listen so übernehmen, wie sie
    im Chat erschienen sind. Anhänge/Bilder als "[Anhang: <Name oder
    Beschreibung>]" markieren.>
  PROMPT

  def chat_import_prompt
    Setting.get("chat_import_prompt", default: CHAT_IMPORT_PROMPT_DEFAULT)
  end

  # #672 (Hans, 2026-06-13): Auftrags-Vorlage für die Wikilink-Recherche
  # (🔍 an einem fehlenden Entitäts-Link, #655/#659). Editierbar in
  # Einstellungen → Wissens-Import. Platzhalter `{{title}}` (Entität),
  # `{{url}}` (Primär-Quelle), `{{source}}` (Quell-KI-Titel). Die
  # mechanischen Schluss-Zeilen (PATCH/Job-ID/done) hängt der Server an —
  # sie gehören nicht in die editierbare Prosa. „Knowledge-Item-Karte"
  # absichtlich vermieden: nicht jeder Item-Type ist eine KI-Karte; die
  # Feld-Vorgaben je Typ stehen im verlinkten Verfahren.
  WIKILINK_RESEARCH_PROMPT_DEFAULT = <<~PROMPT.freeze
    Recherche-Auftrag aus [[{{source}}]]

    Bitte einen passenden Wissens-Eintrag (KI) anlegen für **{{title}}** — Item-Type selbst wählen (Person / Organisation / Quelle / Notiz).

    Welche Felder je Item-Type zu füllen sind, steht im jeweiligen Verfahren: [[Verfahren: Entitäts-Recherche]] für Personen/Organisationen/Quellen, [[Verfahren: Recherche]] für Sachverhalte.

    Primär-Quelle: {{url}}
  PROMPT

  def wikilink_research_prompt
    Setting.get("wikilink_research_prompt", default: WIKILINK_RESEARCH_PROMPT_DEFAULT)
  end

  # Baut einen Turbo-Stream-Append, der einen Toast in den globalen
  # toast_stack einblendet. Wird von Controllern in Stream-Responses
  # mitgeschickt: `[..., toast_stream(...)]`.
  #
  # Beispiel:
  #   turbo_stream.replace(...) +
  #   helpers.toast_stream(message: "Thema entfernt",
  #                        undo_url: task_topics_path(...),
  #                        undo_payload: { topic_id: "bauamt" })
  def toast_stream(message:, undo_url: nil, undo_method: :post, undo_payload: {})
    turbo_stream.append("toast_stack",
      partial: "shared/toast",
      locals: { message: message, undo_url: undo_url,
                undo_method: undo_method, undo_payload: undo_payload })
  end

  # Toggle-Link für erledigte Aufgaben ausblenden/anzeigen.
  # Bewahrt alle bestehenden Query-Parameter; kippt nur show_done.
  def task_done_filter_link(show_done)
    q = request.query_parameters.dup
    if show_done
      q.delete("show_done")   # Default ist "ausblenden", darum Param ganz weg
      label = "Erledigte ausblenden"
    else
      q["show_done"] = "1"
      label = "Erledigte anzeigen"
    end
    href = q.empty? ? request.path : "#{request.path}?#{q.to_query}"
    link_to label, href, class: "text-xs text-slate-500 hover:text-slate-900 whitespace-nowrap"
  end

  # #619 Stufe 3: Übersetzungen für die JS-Schicht (Stimulus-Confirms/
  # Toasts/Fehler). Rendert window.MIO_I18N (flacher js.*-Namespace in der
  # aktuellen Locale) + window.t(key, vars) VOR den Controllern. window.t
  # fällt bei fehlendem Key auf den Key zurück (nie undefined).
  def js_i18n_tag
    payload = flatten_i18n_namespace("js", I18n.t("js", default: {}))
    # #757 (Hans, 2026-06-22): window.t akzeptiert Keys MIT und OHNE
    # `js.`-Präfix. Der Export flacht unter `js.<ns>.<key>` ab; viele
    # Controller (ui_inspector, cm6, diagnostic, stack_history, …) rufen aber
    # `window.t("<ns>.<key>")` ohne Präfix — seit der JS-i18n-Umstellung (#619
    # Stufe 3) lieferten die deshalb den ROHEN Key (z.B. „ui_inspector.region_
    # card" statt „Card"). Fallback auf `js.<key>` repariert alle auf einmal,
    # ohne bestehende `js.`-präfixte Aufrufe zu brechen.
    javascript_tag(
      "window.MIO_I18N=#{payload.to_json};" \
      "window.t=function(key,vars){var m=window.MIO_I18N||{};" \
      "var s=m[key]||m['js.'+key]||key;" \
      "if(vars){for(var k in vars){s=s.split('%{'+k+'}').join(vars[k]);}}return s;};"
    )
  end

  # #745: App-Version für die Anzeige (z.B. Footer der Einstellungen).
  # Quelle ist die VERSION-Datei via Miolimos::VERSION.
  def app_version
    Miolimos::VERSION
  end

  private

  def flatten_i18n_namespace(prefix, node, out = {})
    if node.is_a?(Hash)
      node.each { |k, v| flatten_i18n_namespace("#{prefix}.#{k}", v, out) }
    else
      out[prefix] = node.to_s
    end
    out
  end
end
