# #1853 (Hans): Der Zustand des Aufgaben-Reiters einer Themen-Card —
# Umschalter, Filter, Sortierung und die Listen, die daraus folgen.
#
# Warum ein eigenes Objekt (Muster von TaskIndexState, #203): Die Rechnung
# stand in TopicListLoading#load_topic_show_lists, lief also NUR im
# Controller. Der Stapel-Wiederaufbau (`/dashboard?stack=list:topic:<slug>`)
# rendert das Reiter-Partial aber ohne Controller-Lader — dort stand eine
# abgespeckte Zweitfassung IM PARTIAL, die Filter, Status und Sortierung
# ignorierte. Gemessen vor dem Bauen: `?task_status=all` zeigte auf diesem
# Weg KEINE erledigten Aufgaben, über `list_card` schon. Das ist die
# Fehlerklasse aus #563 — dieselbe Regel an zwei Stellen. Jetzt rechnet
# beides hier.
#
# Hans' Punkt 1 („die Einstellungen sollen beibehalten werden") braucht
# genau das: Die Karte im Stapel trägt nur `list:topic:<slug>:<reiter>`
# (#350), keine Query. Wo ein Parameter fehlt, springt deshalb die gemerkte
# Einstellung ein (Vorliebe `listen_einstellungen`, pro Karte — wie die
# Card-Breiten).
#
# Die EINE Regel dazu, an einer Stelle:
#   Ein Parameter, der in der Anfrage VORKOMMT — auch leer — gewinnt.
#   Ein FEHLENDER kommt aus der Vorliebe.
# Formulare schicken ihre Felder immer mit (leer = gelöscht), Links nur die
# gesetzten; deshalb schickt „Zurücksetzen" die Filternamen ausdrücklich
# leer mit, und die Umschalter drücken „zurück zur Vorgabe" als leeren Wert
# aus statt durch Weglassen (sonst holte die Vorliebe den alten Wert
# zurück und der Umschalter klemmte).
class TopicTasksState
  # Was gemerkt wird. `q` fehlt bewusst: Eine Suche, die beim Wiederkommen
  # noch anliegt, versteckt Aufgaben, ohne dass man den Grund sieht.
  MERKBARE_PARAMETER = %w[sort dir priority tag assignee_id creator_id task_status stack_only].freeze

  attr_reader :topic, :actor, :werte, :sort, :dir, :q, :priority, :tag,
              :assignee_id, :creator_id, :task_status, :show_done, :nur_stapel,
              :next_step_task, :open_tasks, :done_tasks

  # Schlüssel der Vorliebe: die Karte samt Reiter, damit zwei Themen
  # verschieden eingestellt sein können.
  def self.karte(topic, reiter = "tasks")
    "topic:#{topic.slug}:#{reiter}"
  end

  def self.parameter_dabei?(params)
    MERKBARE_PARAMETER.any? { |name| params.key?(name) }
  end

  # Die Werte dieser Anfrage: Parameter gewinnen, Vorlieben füllen die
  # Lücken. Auch der Controller ruft das (er speichert, BEVOR gerechnet
  # wird) — zwei Rechnungen dafür wären wieder eine Dopplung.
  def self.werte_aus(params, actor:, topic:)
    gemerkt = actor ? actor.pref_listen_einstellungen(karte(topic)) : {}
    MERKBARE_PARAMETER.each_with_object({}) do |name, h|
      wert = params.key?(name) ? params[name].to_s.strip : gemerkt[name].to_s
      h[name] = wert if wert.present?
    end
  end

  def initialize(topic:, params:, actor:)
    @topic = topic
    @actor = actor
    @werte = self.class.werte_aus(params, actor: actor, topic: topic)

    # Nicht gemerkt, deshalb direkt aus den Parametern.
    @q = params[:q].to_s.strip.presence

    @sort     = @werte["sort"].presence
    @dir      = @werte["dir"].presence
    @priority = @werte["priority"].presence
    @tag      = @werte["tag"].presence

    # #215: Werte wie in TaskQuery#apply_assignee — leer = ich + unzugewiesen,
    # "all" = kein Filter, "others" = jemand anderes, "<id>" = genau der.
    # Alt-Parameter `?mine=1` bleibt auf die eigene Id abgebildet.
    @assignee_id = @werte["assignee_id"].presence
    @assignee_id = actor.id.to_s if @assignee_id.blank? && actor &&
                                    ActiveModel::Type::Boolean.new.cast(params[:mine])

    # #2443: Filter "Erstellt von" - die Regel steht in Task.erstellt_von.
    @creator_id = @werte["creator_id"].presence

    # #484: tri-state Status-Umschalter — offen (Vorgabe) | erledigt | alle.
    @task_status = %w[open done all].include?(@werte["task_status"]) ? @werte["task_status"] : "open"
    @show_done   = @task_status != "open"

    # #1853 Punkt 2 (Hans): „ein weiterer Toggle-Button, der zwischen ‚Alle'
    # und ‚Stack' umschaltet. Mit Stack sieht man nur die Aufgaben, die im
    # Stack sind." Der Stapel ist Sache des Browsers — welche Karten offen
    # sind, weiß nur er. Der Server merkt sich den MODUS, das Ausblenden
    # macht der list-search-Controller (wie der Highlight-Filter aus #782).
    # `|| false`, weil die Umwandlung bei fehlendem Wert nil liefert — und ein
    # nil im View-Vertrag wäre ein Stolperstein für den nächsten Leser.
    @nur_stapel = ActiveModel::Type::Boolean.new.cast(@werte["stack_only"]) || false

    @next_step_task = topic.next_step_task
    @open_tasks     = @task_status == "done" ? Task.none : offene
    @done_tasks     = @task_status == "open" ? Task.none : erledigte
  end

  private

  def offene
    # #2064: Zeile bekommt, wer keine Eltern hat ODER dessen Eltern-Aufgabe
    # in DIESER Liste selbst keine Zeile hat (sonst waere das Kind nur
    # eingeklappt unter ihr zu sehen - oder, wenn sie fehlt, nirgends).
    scope = topic.ordered_tasks.includes(:assignee, :topics, :subtasks, :predecessors)
                 .where(tasks: { status: :open })
                 .merge(Task.als_zeile(eltern_mit_zeile))
                 .where(task_topics: { next_step: false })
    scope = mit_zuweisung(scope)
    scope = mit_filtern(scope)
    if q
      like = "%#{q.downcase}%"
      scope = scope.where("LOWER(tasks.title) LIKE :q OR LOWER(COALESCE(tasks.description, '')) LIKE :q", q: like)
    end
    sortiert(scope)
  end

  def erledigte
    scope = topic.tasks.where(status: :done)
                 .merge(Task.als_zeile(eltern_mit_zeile))
                 .order(completed_at: :desc)
    # key=:assignee_id, weil dieser Scope direkt auf tasks.assignee_id
    # filtert (kein JOIN-Alias), während der offene ihn via includes hat.
    scope = mit_zuweisung(scope, key: :assignee_id)
    scope = mit_filtern(scope)
    # #1946 (Hans): „Wenn man die Sortierung nach Geändert wählt und dann die
    # Sortierreihenfolge umkehrt — passiert nichts." Die ERLEDIGTE Liste stand
    # fest auf `completed_at: :desc`; bei vielen erledigten Aufgaben ist sie
    # die Liste, die den Reiter füllt. `sortiert` gibt den Scope bei leerer
    # oder manueller Sortierung unverändert zurück — die Vorgabe „zuletzt
    # erledigt zuerst" bleibt damit erhalten.
    sortiert(scope)
  end

  # #2064: Welche Aufgaben zeigt DIESE Karte selbst als Zeile? Die Antwort
  # haengt am Status-Umschalter: Bei "offen" rendert eine erledigte
  # Eltern-Aufgabe ihre Kinder nicht (sie hat keine Zeile), bei "alle" schon.
  # Spiegelt sich das nicht, erscheint ein Kind doppelt - einmal eingeklappt
  # unter der Eltern-Aufgabe und einmal als eigene Zeile. Mein eigener Test
  # hat genau das gefangen.
  def eltern_mit_zeile
    case task_status
    when "done" then topic.tasks.where(status: :done)
    when "all"  then topic.tasks.where(status: [ :open, :done ])
    else             topic.tasks.where(status: :open)
    end
  end

  def mit_filtern(scope)
    scope = scope.where("tasks.tags && ARRAY[?]::varchar[]", [tag]) if tag
    scope = scope.where(tasks: { priority: priority }) if priority && Task.priorities.key?(priority)
    scope.erstellt_von(creator_id)
  end

  def mit_zuweisung(scope, key: nil)
    col = key ? key.to_s : "tasks.assignee_id"
    case assignee_id
    when nil
      scope.where("#{col} = ? OR #{col} IS NULL", actor&.id)
    when "all"
      scope
    when "others"
      # #484: jemandem ANDEREN zugewiesen.
      scope.where("#{col} IS NOT NULL AND #{col} <> ?", actor&.id)
    else
      key ? scope.where(key => assignee_id) : scope.where(tasks: { assignee_id: assignee_id })
    end
  end

  # #148: nicht-default-Sortierungen. Vorgabe `manual`
  # (= task_topics.position) bleibt unangetastet.
  def sortiert(scope)
    return scope if sort.blank? || sort == "manual"

    # #1934: Ohne ausdrückliche Richtung ist aufsteigend die Vorgabe — bei
    # „Letzte Antwort" wäre das die ÄLTESTE oben. Wie in TaskQuery (SORT_KEYS)
    # gilt dort deshalb absteigend.
    gewaehlt  = dir.presence || (sort == "last_reply" ? "desc" : "asc")
    direction = gewaehlt == "desc" ? :desc : :asc
    case sort
    when "title"      then scope.reorder(Arel.sql("LOWER(tasks.title) #{direction}"))
    when "priority"   then scope.reorder(priority: direction, due_date: :asc)
    when "due_date"   then scope.reorder(Arel.sql("tasks.due_date #{direction} NULLS LAST"))
    when "updated_at" then scope.reorder(updated_at: direction)
    # #2111: qualifiziert wie in TaskQuery — der Reiter joint task_topics und
    # kann Unteraufgaben mitziehen, `id` allein waere ambiguous.
    when "id"         then scope.reorder(tasks: { id: direction })
    # #1934: derselbe Ausdruck wie in TaskQuery — er steht in Task.
    when "last_reply" then scope.reorder(Arel.sql("#{Task.letzte_antwort_sql} #{direction} NULLS LAST"))
    else scope
    end
  end
end
