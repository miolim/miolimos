# #271: Vorlieben pro Actor — gespeichert in actors.preferences (jsonb).
# Zentral hier definiert: Default-Werte + Typkonvertierung + erlaubte
# Werte. Konsumenten (View / Controller / JS-data-Attribute) gehen ueber
# diese Helper, nicht direkt an die jsonb-Hash, damit Bezeichnungen
# stabil bleiben.
module ActorPreferences
  extend ActiveSupport::Concern

  # #1500 (aus immoos uebernommen, Hans): „Im Moment macht jeder Nutzer die
  # Einstellungen in den Vorlieben für sich selbst, ausgehend von einem
  # ‚organisch gewachsenen‘ Standard. Ich würde gern als Admin diesen Standard
  # für neue Nutzer vorher auf meinen aktuellen Stand festlegen können."
  #
  # Die Vorgabe wirkt bei der ANLAGE eines Actors, nicht beim Lesen: Ein neuer
  # Nutzer bekommt sie einmal in seine eigenen Vorlieben kopiert und ist danach
  # Herr darüber. Die Alternative — beim Lesen über die Vorgabe hinweglesen —
  # wäre bequemer zu bauen und falsch: Sie änderte rückwirkend die Oberfläche
  # aller, die einen Wert nie angefasst haben, und niemand könnte eine Vorgabe
  # bewusst „so lassen wie sie ist". Gefragt war ausdrücklich der Standard für
  # NEUE Nutzer.
  #
  # Abgelegt im generischen Setting-Speicher, damit dafür keine Spalte und
  # keine Migration nötig ist.
  DEFAULTS_SETTING_KEY = "actor_preference_defaults".freeze

  included do
    before_create :vorlieben_aus_vorgabe
  end

  class_methods do
    # Die hinterlegte Vorgabe. Kaputtes JSON ist kein Grund, die Anlage eines
    # Nutzers scheitern zu lassen — dann gilt eben keine Vorgabe.
    def global_defaults
      roh = Setting.get(DEFAULTS_SETTING_KEY)
      return {} if roh.blank?

      wert = JSON.parse(roh)
      wert.is_a?(Hash) ? wert : {}
    rescue JSON::ParserError
      {}
    end

    def global_defaults? = global_defaults.any?

    # Gespeichert wird nur, was auch eine Vorliebe IST: Der Weg durch
    # `pruefe_vorlieben` einer Wegwerf-Instanz filtert unbekannte und
    # unsinnige Schlüssel genauso wie beim Speichern am Nutzer. Damit kann
    # hier nichts landen, was dort nicht ankäme.
    def global_defaults=(vorlieben)
      probe = new(preferences: {})
      probe.pruefe_vorlieben(vorlieben.to_h)
      Setting.set(DEFAULTS_SETTING_KEY, probe.preferences.to_json)
    end

    def reset_global_defaults!
      Setting.where(key: DEFAULTS_SETTING_KEY).delete_all
    end
  end

  # Card-Breiten in rem pro Card-Kind. Aktuelle Defaults entsprechen den
  # bisher hartcodierten Werten in den *_blade_card-Partials.
  # #1152-Aufraeumen: die Keys sind die Kind-Namen, die der Blade-Stack aus
  # den Stack-IDs ableitet (_cardKind in blade_stack_resize.js) — nur unter
  # diesen Namen wirkt eine Breite auch. Die frueheren Keys "source",
  # "list_tasks", "topic_list" passten nicht ("src", "list:tasks",
  # "list:topic") und waren dadurch wirkungslos; "list_default" hatte
  # clientseitig nie einen Abnehmer. Migration 20260725231000 benennt
  # gespeicherte Vorlieben entsprechend um.
  CARD_WIDTH_DEFAULTS = {
    "task"          => 36,
    "topic"         => 36,
    "list:topic"    => 60,   # die Multi-Tab-Topic-Listen-Card ist breiter
    "topic_render"  => 60,   # #357: Rendering-Blade (Work-Tree-Render)
    "ki"            => 36,
    "ki_refs"       => 44,   # #343: Reference-Blade (KI)
    "topic_refs"    => 44,   # #352-follow: Reference-Blade (Topic-Work-Tree)
    "src"           => 36,
    "awaiting"      => 36,
    "communication" => 36,
    "list:tasks"    => 42
  }.freeze

  # Wheel-Speed in {threshold, lock_ms}. Niedriger = empfindlicher.
  WHEEL_PRESETS = {
    "slow"   => { "threshold" => 60, "lock_ms" => 200 },
    "normal" => { "threshold" => 20, "lock_ms" => 110 },
    "fast"   => { "threshold" => 10, "lock_ms" => 60  }
  }.freeze

  # #619 (Hans, 2026-06-18): UI-Sprache pro Nutzer. Muss zu
  # config.i18n.available_locales passen. Default folgt der App-
  # Default-Locale (:de), wenn nichts gewaehlt ist.
  LOCALES = %w[de en].freeze

  def pref_locale
    val = preferences["locale"].to_s
    LOCALES.include?(val) ? val : I18n.default_locale.to_s
  end

  # #1027 (Hans, 2026-07-16): Womit „E-Mail schreiben" öffnet. "auto"
  # (Default) = Gmail-Compose im Browser, wenn der Actor ein eigenes
  # Google-Konto verbunden hat, sonst der Standard-Mail-Client (mailto:) —
  # Nutzer ohne Gmail-Adresse brauchen keine Einstellung anzufassen.
  MAIL_COMPOSE_TARGETS = %w[auto gmail mailto].freeze

  def pref_mail_compose_target
    val = preferences["mail_compose"].to_s
    val = "auto" unless MAIL_COMPOSE_TARGETS.include?(val)
    return val unless val == "auto"
    google_account_connected? ? "gmail" : "mailto"
  end

  def google_account_connected?
    OauthCredential.active.where(provider: "google", actor_id: id).exists?
  end

  # #1152: neben den festen Default-Kinds auch dynamisch gespeicherte Kinds
  # (per STRG-Doppelklick auf das Resize-Handle, z.B. "list:knowledge_items"
  # oder "document") mit ausliefern — der Client kennt mehr Kinds als die
  # Default-Tabelle, und Settings → Vorlieben zeigt sie so ebenfalls an.
  def pref_card_widths
    saved = preferences["card_widths"] || {}
    CARD_WIDTH_DEFAULTS.merge(saved).transform_values(&:to_f)
  end

  # #1851 (Hans): „Es soll eine Einstellung für einen Card-Typ sein, so wie die
  # Breite bzw. anstatt der Breite. … In den Einstellungen muss es neben der
  # Breite dann ein entsprechendes Häkchen geben, weil beide Werte erfasst
  # werden können müssen."
  #
  # Also NEBEN der Breite, nicht statt ihr: Das Häkchen sagt „nimm den freien
  # Platz", die Breite bleibt als Untergrenze stehen — bleibt weniger übrig,
  # gilt sie.
  def pref_card_full_width
    Array(preferences["card_full_width"]).map(&:to_s)
  end

  def card_full_width?(kind)
    pref_card_full_width.include?(kind.to_s)
  end

  # #1916 (Hans): Tastenmarken am Rücken — Ziffern und die Reihe darunter
  # fokussieren die Card an der entsprechenden Stelle. An, solange niemand
  # ausdrücklich abschaltet: Die Marken sind der Weg, auf dem man die Tasten
  # überhaupt entdeckt.
  #
  # Abschaltbar, weil Einzeltasten ohne Zusatztaste bei Sprachsteuerung
  # ungewollt auslösen (Zugänglichkeitsregel WCAG 2.1.4) — und weil die
  # Kästchen am Rücken Geschmackssache sind.
  def pref_stack_tastenmarken
    val = preferences["stack_tastenmarken"]
    val.nil? ? true : ActiveModel::Type::Boolean.new.cast(val)
  end

  # #1853 (Hans): Gemerkte Listen-Einstellungen pro Karte —
  # { "topic:<slug>:tasks" => { "task_status" => "all", … } }.
  #
  # Die Listen-Leiste hält ihren Zustand in der URL-Query und NUR dort (#87,
  # bewusst: teilbar und verlinkbar). Im Stapel trägt eine Karte aber nur ihre
  # Kennung `list:topic:<slug>:<reiter>` (#350) — beim Wiederkommen ist die
  # Query weg, und der Server fiel auf seine Vorgaben zurück. Gemerkt wird
  # deshalb wie die Card-Breiten: pro Karte, in den Vorlieben. Die Query
  # bleibt der Weg zu teilen; die Vorliebe ist die Vorgabe, wenn keine kommt.
  #
  # Welche Parameter in Frage kommen, sagt TopicTasksState::MERKBARE_PARAMETER
  # — eine Whitelist, keine Zeichenregel: Die Werte werden anschließend als
  # Parameter behandelt, also wird nur gemerkt, was dort benannt ist.
  LISTEN_EINSTELLUNG_KARTE = /\A[a-z0-9_:.-]{1,96}\z/i

  def pref_listen_einstellungen(karte)
    werte = preferences["listen_einstellungen"]
    werte = werte.is_a?(Hash) ? werte[karte.to_s] : nil
    werte.is_a?(Hash) ? werte.transform_values(&:to_s) : {}
  end

  def pref_wheel_preset
    val = preferences["wheel_preset"].to_s
    WHEEL_PRESETS.key?(val) ? val : "normal"
  end

  def pref_wheel
    WHEEL_PRESETS[pref_wheel_preset]
  end

  # #373 Phase A (Hans, 2026-05-26): Anzeige-Schalter fuer den CM6-
  # Markdown-Editor. Default off — Phase A liefert noch keine eigenen
  # Decorations; sobald Phase B/C drin sind, kann der Default kippen.
  # URL-Param `?cm6=1`/`?cm6=0` ueberschreibt diese Pref pro Request.
  def pref_cm6_editor?
    preferences["cm6_editor"] == true
  end

  # #435 (Hans, 2026-06-01): Anzahl der "zuletzt geoeffneten Topics", die die
  # Sidebar im Sticky-Bereich zeigt. Default 5, 0 = aus, Obergrenze 20.
  SIDEBAR_RECENT_TOPICS_DEFAULT = 5
  SIDEBAR_RECENT_TOPICS_MAX     = 20

  def pref_sidebar_recent_topics_count
    raw = preferences["sidebar_recent_topics_count"]
    return SIDEBAR_RECENT_TOPICS_DEFAULT if raw.nil?
    raw.to_i.clamp(0, SIDEBAR_RECENT_TOPICS_MAX)
  end

  # #846 (Hans, 2026-07-06): Konfigurierbares Sidebar-Layout pro Actor.
  # Jeder Sidebar-Eintrag hat eine feste ID; das Layout ordnet die IDs den
  # drei Bereichen zu und legt die Reihenfolge INNERHALB pinned/scroll fest:
  #   - "pinned" = fest oben (sticky), sichtbar auch beim Scrollen
  #   - "scroll" = mitscrollender Hauptbereich
  #   - "hidden" = gar nicht angezeigt
  SIDEBAR_SECTIONS = %w[pinned scroll hidden].freeze

  # Alle bekannten Sidebar-Eintraege mit Default-Bereich, in Default-
  # Reihenfolge (entspricht der bisher hartcodierten Sidebar). Neue Eintraege
  # HIER ergaenzen — Default-Bereich nie "hidden", damit ein neuer Eintrag
  # bei bereits angepassten Nutzern sichtbar hinten im Scrollbereich auftaucht
  # (niemand verpasst ein neues Feature; ausblenden kann man selbst).
  SIDEBAR_ITEM_DEFAULTS = [
    ["dashboard",      "pinned"],
    ["pinned",         "pinned"],
    ["history",        "pinned"],
    ["recent_topics",  "pinned"],
    ["topics",         "scroll"],
    ["inbox",          "scroll"],
    ["tasks",          "scroll"],
    ["trash",          "scroll"],
    ["awaitings",      "scroll"],
    ["communications", "scroll"],
    ["knowledge",      "scroll"],
    ["persons",        "scroll"],
    ["times",          "scroll"],
    ["calendar",       "scroll"],
    ["documents",      "scroll"],
    ["invoices",       "scroll"],
    ["sources",        "scroll"],
    ["docs",           "scroll"],
    ["tags",           "scroll"]
  ].freeze

  SIDEBAR_ITEM_IDS = SIDEBAR_ITEM_DEFAULTS.map(&:first).freeze

  # #1612 (Hans): „Stattdessen soll es möglich sein, in den Vorlieben freie
  # Überschriften für die Sidebar zu definieren. Die sollen auch wie
  # Aufklapp-Menüs funktionieren …" — Klappzustand in den Vorlieben (a),
  # bestehende Nutzer starten ohne Überschriften (b).
  #
  # Eine Überschrift ist ein weiterer Eintrag im Layout (`heading:<token>`),
  # ihr Name steht in `preferences["sidebar_headings"]`. Damit gilt für
  # Überschriften alles, was das Layout schon kann — ziehen, verschieben,
  # ausblenden, und der Standard für neue Nutzer (#1500) nimmt sie mit.
  SIDEBAR_HEADING_PREFIX   = "heading:".freeze
  SIDEBAR_HEADING_TOKEN    = /\A[0-9a-f]{8}\z/
  SIDEBAR_HEADING_NAME_MAX = 40

  def self.sidebar_heading_id?(id)    = id.to_s.start_with?(SIDEBAR_HEADING_PREFIX)
  def self.sidebar_heading_token(id)  = id.to_s.delete_prefix(SIDEBAR_HEADING_PREFIX)

  # #1974 (Hans): „… dass man eine oder mehrere dieser Zuletzt-geöffnet Listen
  # erzeugen kann (mit jeweils der Angabe, wie lang die Liste sein soll) und
  # jeweils auswählen kann, welche Entität angezeigt werden soll."
  #
  # Dasselbe Muster wie die Überschriften: ein Layout-Eintrag `recent:<token>`,
  # die Einzelheiten in einer eigenen Vorliebe. Damit erbt die Liste alles, was
  # das Layout kann — ziehen, verschieben, ausblenden.
  #
  # Der alte Eintrag `recent_topics` bleibt, was er ist: die Themen-Liste mit
  # der Länge aus `sidebar_recent_topics_count`. Für niemanden ändert sich
  # etwas, und beide Wege laufen durch dieselbe Darstellung.
  SIDEBAR_RECENT_PREFIX = "recent:".freeze
  SIDEBAR_RECENT_TOKEN  = /\A[0-9a-f]{8}\z/
  SIDEBAR_RECENT_MAX    = 20

  def self.sidebar_recent_id?(id)   = id.to_s.start_with?(SIDEBAR_RECENT_PREFIX)
  def self.sidebar_recent_token(id) = id.to_s.delete_prefix(SIDEBAR_RECENT_PREFIX)

  # { token => { "art" => "task", "anzahl" => 5 } } — nur gültige Tokens mit
  # einer Art, die es im Verzeichnis gibt.
  def pref_sidebar_recent_lists
    raw = preferences["sidebar_recent_lists"]
    return {} unless raw.is_a?(Hash)

    raw.each_with_object({}) do |(token, wert), h|
      t = token.to_s
      next unless t.match?(SIDEBAR_RECENT_TOKEN)
      art = (wert.is_a?(Hash) ? (wert["art"] || wert[:art]) : nil).to_s
      next unless ZuletztGeoeffnet.kennt?(art)
      anzahl = (wert.is_a?(Hash) ? (wert["anzahl"] || wert[:anzahl]) : nil).to_i
      h[t] = { "art" => art, "anzahl" => anzahl.clamp(1, SIDEBAR_RECENT_MAX) }
    end
  end

  # { token => Name } — nur gültige Tokens mit nicht-leerem Namen.
  def pref_sidebar_headings
    raw = preferences["sidebar_headings"]
    return {} unless raw.is_a?(Hash)

    raw.each_with_object({}) do |(token, name), h|
      t = token.to_s
      n = name.to_s.strip
      h[t] = n if t.match?(SIDEBAR_HEADING_TOKEN) && n.present?
    end
  end

  # #2962: Leisten-Einträge, deren Untermenü (zuletzt geöffnete) aufgeklappt
  # ist — nur solche, die eines haben können.
  def pref_sidebar_open_submenus
    Array(preferences["sidebar_open_submenus"]).map(&:to_s) & ZuletztGeoeffnet::LEISTE.keys
  end

  # Tokens der zugeklappten Überschriften — nur solche, die es gibt.
  def pref_sidebar_collapsed_headings
    known = pref_sidebar_headings
    Array(preferences["sidebar_collapsed_headings"]).map(&:to_s).select { |t| known.key?(t) }
  end

  # #1582 (Hans): „Man soll festlegen können, welcher Stack beim Programmstart
  # als erstes angezeigt wird. […] Es soll auch möglich sein, mit einem leeren
  # Stack, also ohne voreingestellte Card zu starten."
  #
  # Zur Wahl stehen das Dashboard (wie bisher, inklusive des zuletzt offenen
  # Stacks, #1066), ein leerer Stack und jeder Seitenleisten-Eintrag, der eine
  # eigene Seite hat — dieselben IDs wie im Sidebar-Layout, damit ein neuer
  # Eintrag dort auch hier ohne weitere Pflege auftaucht. „Zuletzt geöffnet"
  # ist eine Themen-Liste in der Leiste, kein Ziel.
  START_STACK_DEFAULT = "dashboard".freeze
  START_STACK_EMPTY   = "empty".freeze
  START_STACK_OPTIONS = ([START_STACK_DEFAULT, START_STACK_EMPTY] +
                         (SIDEBAR_ITEM_IDS - %w[dashboard recent_topics])).freeze

  def pref_start_stack
    val = preferences["start_stack"].to_s
    START_STACK_OPTIONS.include?(val) ? val : START_STACK_DEFAULT
  end

  # Default-Layout ohne konkreten Actor (Fallback, wenn current_actor fehlt).
  def self.default_sidebar_layout
    layout = { "pinned" => [], "scroll" => [], "hidden" => [] }
    SIDEBAR_ITEM_DEFAULTS.each { |id, sec| layout[sec] << id }
    layout
  end

  # Effektives Layout: startet vom gespeicherten Wert, ergaenzt fehlende
  # (= neu hinzugekommene) IDs an ihrem Default-Platz und wirft unbekannte
  # IDs weg. So bleibt die Sidebar nach einem Update vollstaendig, ohne dass
  # ein altes gespeichertes Layout neue Eintraege verschluckt.
  def pref_sidebar_layout
    saved  = preferences["sidebar_layout"]
    placed = {}
    result = { "pinned" => [], "scroll" => [], "hidden" => [] }
    headings = pref_sidebar_headings   # #1612
    recent   = pref_sidebar_recent_lists   # #1974
    if saved.is_a?(Hash)
      SIDEBAR_SECTIONS.each do |sec|
        Array(saved[sec]).each do |raw_id|
          id = raw_id.to_s
          next unless sidebar_layout_id?(id, headings, recent)
          next if placed[id]
          result[sec] << id
          placed[id] = true
        end
      end
    end
    SIDEBAR_ITEM_DEFAULTS.each do |id, default_sec|
      next if placed[id]
      result[SIDEBAR_SECTIONS.include?(default_sec) ? default_sec : "scroll"] << id
      placed[id] = true
    end
    result
  end

  # #1109 (Hans, 2026-07-22): Konfigurierbare Topbar pro Actor — gleiches
  # Muster wie das Sidebar-Layout (#846). Jedes anpassbare Topbar-Element
  # hat eine feste ID; das Layout ordnet die IDs den Bereichen zu und legt
  # die Reihenfolge fest:
  #   - "left"   = links nach dem Suchfeld (Quick-Create-Zone)
  #   - "right"  = rechte Icon-Gruppe (vor Name/Abmelden)
  #   - "hidden" = gar nicht angezeigt
  # NICHT konfigurierbar (Grundfunktionen): Mobile-Navigation, Suche,
  # Actor-Name, Abmelden, die Mobile-Blade-Zaehler.
  TOPBAR_SECTIONS = %w[left right hidden].freeze

  # Default-Reihenfolge = die bisher hartcodierte Topbar. Neue Elemente HIER
  # ergaenzen — Default-Bereich nie "hidden" (siehe SIDEBAR_ITEM_DEFAULTS).
  TOPBAR_ITEM_DEFAULTS = [
    ["quick_task",     "left"],
    ["quick_awaiting", "left"],
    ["quick_ki",       "left"],
    ["quick_person",   "left"],
    ["quick_inbox",    "left"],
    ["timer",          "left"],
    ["theme",          "right"],
    ["shortcuts",      "right"],
    ["inspector",      "right"],
    ["diagnostic",     "right"]
  ].freeze

  TOPBAR_ITEM_IDS = TOPBAR_ITEM_DEFAULTS.map(&:first).freeze

  def self.default_topbar_layout
    layout = { "left" => [], "right" => [], "hidden" => [] }
    TOPBAR_ITEM_DEFAULTS.each { |id, sec| layout[sec] << id }
    layout
  end

  # Effektives Layout: gespeicherter Wert + fehlende (neue) IDs am Default-
  # Platz, unbekannte IDs fliegen raus — identische Semantik wie
  # pref_sidebar_layout.
  def pref_topbar_layout
    saved  = preferences["topbar_layout"]
    placed = {}
    result = { "left" => [], "right" => [], "hidden" => [] }
    if saved.is_a?(Hash)
      TOPBAR_SECTIONS.each do |sec|
        Array(saved[sec]).each do |raw_id|
          id = raw_id.to_s
          next unless TOPBAR_ITEM_IDS.include?(id)
          next if placed[id]
          result[sec] << id
          placed[id] = true
        end
      end
    end
    TOPBAR_ITEM_DEFAULTS.each do |id, default_sec|
      next if placed[id]
      result[TOPBAR_SECTIONS.include?(default_sec) ? default_sec : "left"] << id
      placed[id] = true
    end
    result
  end

  def update_preferences(updates)
    pruefe_vorlieben(updates)
    save!
  end

  # #1500: Die Prüfung ist von der Speicherung getrennt — dieselben Regeln
  # gelten für die Vorlieben eines Nutzers UND für die Vorgabe, die ein Admin
  # für neue Nutzer hinterlegt. Zwei Filter für dieselbe Frage wären genau das
  # Auseinanderdriften, gegen das die Tabelle oben angelegt ist.
  def pruefe_vorlieben(updates)
    new_prefs = preferences.deep_dup
    schluessel = updates.keys.map(&:to_s)
    # #1612: Überschriften ZUERST — das Layout darf nur Überschriften führen,
    # deren Namen es gibt, egal in welcher Reihenfolge die Schlüssel kommen.
    if schluessel.include?("sidebar_headings")
      roh = updates["sidebar_headings"] || updates[:sidebar_headings]
      new_prefs["sidebar_headings"] = sanitize_sidebar_headings(roh)
    end
    # #1974: dieselbe Reihenfolge-Frage wie bei den Überschriften — das Layout
    # darf nur Listen führen, deren Beschreibung es gibt.
    if schluessel.include?("sidebar_recent_lists")
      roh = updates["sidebar_recent_lists"] || updates[:sidebar_recent_lists]
      new_prefs["sidebar_recent_lists"] = sanitize_sidebar_recent_lists(roh)
    end
    updates.each do |key, value|
      case key.to_s
      when "card_widths"
        # #1152: auch dynamische Client-Kinds ("list:knowledge_items",
        # "document", …) zulassen — sanitisiert statt Whitelist, weil der
        # Blade-Stack seine Kinds aus den Stack-IDs ableitet und die Liste
        # clientseitig waechst. Wertebereich wie das Settings-Formular.
        cleaned = value.to_h.each_with_object({}) do |(k, v), h|
          key = k.to_s
          next unless key.match?(/\A[a-z0-9_:.-]{1,64}\z/i)
          h[key] = v.to_f.clamp(16.0, 120.0)
        end
        new_prefs["card_widths"] = (new_prefs["card_widths"] || {}).merge(cleaned)
      when "card_full_width"
        # #1851: Liste der Kartenarten, die den freien Platz nehmen. Dieselbe
        # Zeichen-Regel wie bei card_widths — die Arten wachsen clientseitig.
        new_prefs["card_full_width"] = Array(value).map(&:to_s)
          .select { |k| k.match?(/\A[a-z0-9_:.-]{1,64}\z/i) }.uniq
      when "listen_einstellungen"
        # #1853: Je Karte ERSETZEN, über die Karten hinweg mischen. Wer einen
        # Filter wegnimmt, schickt den Schlüssel nicht mehr mit — ein Merge
        # innerhalb der Karte ließe ihn stehen. Leere Karten fallen heraus,
        # damit der Hash nicht mit Leichen wächst.
        bisher = new_prefs["listen_einstellungen"]
        bisher = {} unless bisher.is_a?(Hash)
        sauber = value.to_h.each_with_object({}) do |(karte, werte), h|
          name = karte.to_s
          next unless name.match?(LISTEN_EINSTELLUNG_KARTE)
          next unless werte.respond_to?(:to_h)
          h[name] = werte.to_h.each_with_object({}) do |(param, wert), e|
            p_name = param.to_s
            next unless TopicTasksState::MERKBARE_PARAMETER.include?(p_name)
            w = wert.to_s.strip
            e[p_name] = w if w.present? && w.length <= 64
          end
        end
        new_prefs["listen_einstellungen"] = bisher.merge(sauber).reject { |_, v| v.blank? }
      when "stack_tastenmarken"
        # #1916: Ein Häkchen — die Marken am Rücken samt Tastenzugriff.
        new_prefs["stack_tastenmarken"] = ActiveModel::Type::Boolean.new.cast(value)
      when "wheel_preset"
        new_prefs["wheel_preset"] = value.to_s if WHEEL_PRESETS.key?(value.to_s)
      when "cm6_editor"
        new_prefs["cm6_editor"] = ActiveModel::Type::Boolean.new.cast(value)
      when "sidebar_recent_topics_count"
        new_prefs["sidebar_recent_topics_count"] = value.to_i.clamp(0, SIDEBAR_RECENT_TOPICS_MAX)
      when "sidebar_layout"
        new_prefs["sidebar_layout"] = sanitize_sidebar_layout(value, new_prefs["sidebar_headings"],
                                                              new_prefs["sidebar_recent_lists"])
        # #1974 R2: Das Layout entscheidet, welche Listen es GIBT. Wer die
        # letzte Liste entfernt, schickt gar kein `sidebar_recent_lists` mehr
        # mit (ein leerer Hash fällt aus den Parametern heraus) — ohne diese
        # Zeile bliebe ihre Beschreibung als Leiche stehen.
        gefuehrt = new_prefs["sidebar_layout"].values.flatten
                     .select { |id| ActorPreferences.sidebar_recent_id?(id) }
                     .map { |id| ActorPreferences.sidebar_recent_token(id) }
        if new_prefs["sidebar_recent_lists"].is_a?(Hash)
          new_prefs["sidebar_recent_lists"] = new_prefs["sidebar_recent_lists"].slice(*gefuehrt)
        end
      when "sidebar_collapsed_headings"
        # #1612: als kommagetrennter Text (Stimulus) oder Liste (Vorgabe #1500).
        tokens = value.is_a?(String) ? value.split(",") : Array(value)
        new_prefs["sidebar_collapsed_headings"] = tokens.map { |t| t.to_s.strip }.reject(&:blank?).uniq
      when "sidebar_open_submenus"
        # #2962: kommagetrennter Text vom sidebar-Controller, wie die Überschriften.
        ids = value.is_a?(String) ? value.split(",") : Array(value)
        new_prefs["sidebar_open_submenus"] = ids.map { |i| i.to_s.strip }.uniq & ZuletztGeoeffnet::LEISTE.keys
      when "topbar_layout"
        new_prefs["topbar_layout"] = sanitize_topbar_layout(value)
      when "locale"
        new_prefs["locale"] = value.to_s if LOCALES.include?(value.to_s)
      when "mail_compose"
        new_prefs["mail_compose"] = value.to_s if MAIL_COMPOSE_TARGETS.include?(value.to_s)
      when "start_stack"
        new_prefs["start_stack"] = value.to_s if START_STACK_OPTIONS.include?(value.to_s)
      end
    end
    # #1612: Wird das Layout gespeichert, fallen Überschriften weg, die nicht
    # mehr darin stehen — im Editor gelöscht heißt: das Formular schickt sie
    # nicht mehr (bei der letzten fehlt der Schlüssel ganz).
    if schluessel.include?("sidebar_layout")
      im_layout = new_prefs["sidebar_layout"].values.flatten
                    .select { |id| ActorPreferences.sidebar_heading_id?(id) }
                    .map { |id| ActorPreferences.sidebar_heading_token(id) }
      bisher = new_prefs["sidebar_headings"].is_a?(Hash) ? new_prefs["sidebar_headings"] : {}
      new_prefs["sidebar_headings"] = bisher.slice(*im_layout)
    end
    if new_prefs.key?("sidebar_collapsed_headings")
      bekannt = new_prefs["sidebar_headings"].is_a?(Hash) ? new_prefs["sidebar_headings"] : {}
      new_prefs["sidebar_collapsed_headings"] = Array(new_prefs["sidebar_collapsed_headings"]).select { |t| bekannt.key?(t) }
    end
    self.preferences = new_prefs
  end

  private

  # #1500: Ein neuer Actor erbt die hinterlegte Vorgabe — einmal, bei der
  # Anlage. Was beim Anlegen ausdrücklich mitgegeben wurde, gewinnt: Die
  # Vorgabe ist ein Startpunkt, keine Übersteuerung.
  def vorlieben_aus_vorgabe
    vorgabe = self.class.global_defaults
    return if vorgabe.empty?

    self.preferences = vorgabe.deep_merge(preferences || {})
  end

  # #846: Sidebar-Layout aus dem Form-Input saeubern. Akzeptiert je Bereich
  # ein Array oder einen komma-separierten String (Hidden-Field), behaelt nur
  # bekannte IDs, dedupliziert ueber alle Bereiche (eine ID kann nur an einem
  # Ort liegen). Reihenfolge = Eingabe-Reihenfolge. Fehlende IDs werden beim
  # Auslesen (pref_sidebar_layout) automatisch ergaenzt, hier NICHT.
  # #1612: Layout-ID gültig = fester Eintrag ODER Überschrift mit Namen.
  def sidebar_layout_id?(id, headings, recent_lists = nil)
    return true if SIDEBAR_ITEM_IDS.include?(id)
    # #1974: eine Zuletzt-geöffnet-Liste gilt, solange es ihre Beschreibung gibt
    # — dieselbe Regel wie bei einer Überschrift ohne Namen.
    if ActorPreferences.sidebar_recent_id?(id)
      return (recent_lists || pref_sidebar_recent_lists)
               .key?(ActorPreferences.sidebar_recent_token(id))
    end
    return false unless ActorPreferences.sidebar_heading_id?(id)

    (headings || {}).key?(ActorPreferences.sidebar_heading_token(id))
  end

  # #1612: { token => Name } aus dem Formular — Token 8 Hex-Zeichen, Name
  # getrimmt, Leerraum zusammengezogen, gekürzt; leere Namen fallen weg.
  def sanitize_sidebar_headings(value)
    src = value.respond_to?(:to_h) ? value.to_h : {}
    src.each_with_object({}) do |(token, name), h|
      t = token.to_s
      n = name.to_s.squish.first(SIDEBAR_HEADING_NAME_MAX)
      h[t] = n if t.match?(SIDEBAR_HEADING_TOKEN) && n.present?
    end
  end

  # #1974: { token => { art, anzahl } } aus dem Formular. Unbekannte Arten und
  # kaputte Tokens fallen weg; die Länge wird in die erlaubte Spanne gezogen.
  def sanitize_sidebar_recent_lists(value)
    src = value.respond_to?(:to_h) ? value.to_h : {}
    src.each_with_object({}) do |(token, wert), h|
      t = token.to_s
      next unless t.match?(SIDEBAR_RECENT_TOKEN)
      art = (wert.respond_to?(:[]) ? (wert["art"] || wert[:art]) : nil).to_s
      next unless ZuletztGeoeffnet.kennt?(art)
      anzahl = (wert.respond_to?(:[]) ? (wert["anzahl"] || wert[:anzahl]) : nil).to_i
      h[t] = { "art" => art, "anzahl" => anzahl.clamp(1, SIDEBAR_RECENT_MAX) }
    end
  end

  def sanitize_sidebar_layout(value, headings = nil, recent_lists = nil)
    src    = value.respond_to?(:to_h) ? value.to_h : {}
    seen   = {}
    layout = { "pinned" => [], "scroll" => [], "hidden" => [] }
    SIDEBAR_SECTIONS.each do |sec|
      raw = src[sec] || src[sec.to_sym]
      ids = raw.is_a?(String) ? raw.split(",") : Array(raw)
      ids.each do |raw_id|
        id = raw_id.to_s.strip
        next unless sidebar_layout_id?(id, headings, recent_lists)
        next if seen[id]
        layout[sec] << id
        seen[id] = true
      end
    end
    layout
  end

  # #1109: identische Saeuberung fuers Topbar-Layout (Bereiche/IDs andere).
  def sanitize_topbar_layout(value)
    src    = value.respond_to?(:to_h) ? value.to_h : {}
    seen   = {}
    layout = { "left" => [], "right" => [], "hidden" => [] }
    TOPBAR_SECTIONS.each do |sec|
      raw = src[sec] || src[sec.to_sym]
      ids = raw.is_a?(String) ? raw.split(",") : Array(raw)
      ids.each do |raw_id|
        id = raw_id.to_s.strip
        next unless TOPBAR_ITEM_IDS.include?(id)
        next if seen[id]
        layout[sec] << id
        seen[id] = true
      end
    end
    layout
  end
end
