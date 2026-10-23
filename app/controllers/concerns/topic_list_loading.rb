# #803 (aus #801 R2): Die fünf load_topic_*-Lader + ihre Sort-/Filter-
# Helfer aus dem TopicsController extrahiert — reine Param→Ivar-Glue-Schicht
# für die Topic-Tab-Listen (Wartepunkte, Kommunikation, Wissen, Personen,
# Quellen, Aufgaben). Reines Code-Move, KEIN Verhalten geändert; die
# Ivar-Namen sind der View-Vertrag und bleiben identisch.
module TopicListLoading
  extend ActiveSupport::Concern

  private

  # #1853 (Hans): „beim erneuten Aufruf des Sortier-Menues wird nicht
  # angezeigt, wonach gerade sortiert wird" — der Grund lag tiefer: Sortieren
  # wirkte im Reiter GAR NICHT. @sort/@dir/@q setzte nur TopicsController#show,
  # die Reiter-Klicks laufen aber alle ueber #list_card (und `topic:`-Token
  # ueber #card). Dort blieben die Ivars nil: die Liste blieb in
  # Manuell-Reihenfolge, und das Menue bekam `current_sort: nil` — also war
  # auch nichts zu markieren.
  #
  # Die Zuweisung steht jetzt bei den Verbrauchern (jeder Lader ruft sie),
  # nicht bei den Actions — so kann eine neue Action sie nicht vergessen.
  # Idempotent, #show darf sie weiter vorher setzen.
  def lese_listen_parameter
    @sort = params[:sort].to_s.presence
    @dir  = params[:dir].to_s.presence
    @q    = params[:q].to_s.strip.presence
  end

  # #1920 (Hans): Der Agenten-Reiter zeigt denselben Abschnitt wie das
  # Dashboard, auf dieses Thema gefiltert. Dieselbe Rechnung (AgentBuendel),
  # nur fuer EINEN Agenten.
  def load_topic_agent_bundle
    @agent_buendel = AgentBuendel.fuer_agenten(@topic.default_agent,
                                               betrachter: current_actor,
                                               thema: @topic)
  end

  # #148: Wartepunkte im Topic-Tab — gleiche Filter/Sort-Konventionen
  # wie auf /awaitings, gescopt auf das Topic.
  def load_topic_waiting_list
    lese_listen_parameter
    @awaiting_overdue_only  = ActiveModel::Type::Boolean.new.cast(params[:overdue])
    @awaiting_show_resolved = ActiveModel::Type::Boolean.new.cast(params[:show_resolved])
    scope = @topic.awaitings.includes(:contact_ki)
    scope = @awaiting_show_resolved ? scope.where(status: [:open, :resolved]) : scope.open
    scope = scope.where("follow_up_at < ?", Date.today) if @awaiting_overdue_only
    if @q
      like = "%#{@q.downcase}%"
      scope = scope.where("LOWER(title) LIKE :q OR LOWER(COALESCE(description,'')) LIKE :q", q: like)
    end
    direction = @dir == "desc" ? :desc : :asc
    scope = case @sort
            when "follow_up_at" then scope.order(Arel.sql("follow_up_at #{direction} NULLS LAST"))
            when "created_at"   then scope.order(created_at: direction)
            when "title"        then scope.order(Arel.sql("LOWER(title) #{direction}"))
            else                     scope.by_urgency
            end
    @awaitings = scope
  end

  # #148: Kommunikation im Topic-Tab — Suche + Direction-Filter, Sort
  # (Datum/Absender/Betreff).
  def load_topic_communications_list
    lese_listen_parameter
    @comm_direction = params[:direction].to_s.presence
    scope = @topic.communications
    scope = scope.where(direction: @comm_direction) if @comm_direction
    if @q
      like = "%#{@q.downcase}%"
      scope = scope.where("LOWER(subject) LIKE :q OR LOWER(COALESCE(sender, '')) LIKE :q OR LOWER(COALESCE(body_excerpt, '')) LIKE :q", q: like)
    end
    direction = @dir == "asc" ? :asc : :desc
    scope = case @sort
            when "sender"  then scope.order(Arel.sql("LOWER(COALESCE(sender, '')) #{direction}"), sent_at: :desc)
            when "subject" then scope.order(Arel.sql("LOWER(COALESCE(subject, '')) #{direction}"))
            else                scope.order(sent_at: direction)
            end
    @communications = scope
  end

  # #148: Wissen im Topic-Tab — Suche + Typ-Filter, Sort.
  def load_topic_knowledge_list
    lese_listen_parameter
    @knowledge_item_type = params[:item_type].to_s.presence
    scope = @topic.knowledge_items.browsable   # #436/#932: Reply-KIs UND Personen/Orgs raus (eigene Reiter)
    scope = scope.where(item_type: @knowledge_item_type) if @knowledge_item_type
    if @q
      like = "%#{@q.downcase}%"
      scope = scope.where("LOWER(title) LIKE :q", q: like)
    end
    direction = @dir == "desc" ? :desc : :asc
    @knowledge_items = case @sort
                       when "file_updated_at" then scope.order(file_updated_at: direction)
                       when "file_created_at" then scope.order(file_created_at: direction)
                       when "item_type"       then scope.order(item_type: direction).order(:title)
                       else                        scope.order(Arel.sql("LOWER(title) #{direction}"))
                       end
    @initial_stack_items  = build_initial_stack
    @initial_stack_bodies = bodies_for_initial_stack(@initial_stack_items)
  end

  # #195: Personen-Reiter — Subset des Wissen-Tabs, fix auf
  # item_type=person. Nutzt denselben Stack-Layout.
  def load_topic_persons_list
    lese_listen_parameter
    scope = @topic.knowledge_items.where(item_type: "person")
    if @q
      like = "%#{@q.downcase}%"
      scope = scope.where("LOWER(title) LIKE :q", q: like)
    end
    direction = @dir == "desc" ? :desc : :asc
    @persons_items = case @sort
                     when "file_updated_at" then scope.order(file_updated_at: direction)
                     when "file_created_at" then scope.order(file_created_at: direction)
                     else                        scope.order(Arel.sql("LOWER(title) #{direction}"))
                     end
    @initial_stack_items  = build_initial_stack
    @initial_stack_bodies = bodies_for_initial_stack(@initial_stack_items)
  end

  # #195: Quellen-Reiter — Sources, die als bib_source an mindestens
  # einem KI dieses Themas hängen. Split-Pane-Liste wie /sources, nur
  # gefiltert auf dieses Thema.
  def load_topic_sources_list
    lese_listen_parameter
    # #155 Phase 5c: direkt mit dem Topic verknuepfte Recherche-Quellen
    # (mit Relevanz-Markierung) — getrennt von den ueber KIs zitierten.
    @research_source_topics = @topic.source_topics
                                    .includes(source: [:source_identifiers, :creator_kis])
                                    .order(Arel.sql(
                                      "CASE WHEN relevance = 'relevant' AND reached THEN 0 " \
                                      "WHEN relevance = 'relevant' THEN 1 ELSE 2 END"))
                                    .to_a
    source_ids = @topic.knowledge_items.where.not(bib_source_id: nil)
                        .distinct.pluck(:bib_source_id)
    scope = Source.where(id: source_ids).includes(:source_identifiers, :creator_kis)
    if @q
      like = "%#{@q.downcase}%"
      scope = scope.where("LOWER(title) LIKE :q OR LOWER(slug) LIKE :q", q: like)
    end
    direction = @dir == "desc" ? :desc : :asc
    @sources_items = case @sort
                     when "issued_date" then scope.order(issued_date: direction)
                     when "csl_type"    then scope.order(csl_type: direction).order(:title)
                     else                    scope.order(Arel.sql("LOWER(title) #{direction}"))
                     end
  end

  # Lädt @next_step_task / @open_tasks / @done_tasks für die Topic-Show.
  # Nur Root-Tasks (parent_id nil) als eigene Zeile; Unteraufgaben
  # werden eingerückt unter ihrer Eltern-Aufgabe angezeigt
  # (tasks/_row.html.erb mit Disclosure-Dreieck).
  #
  # #1853: Die Rechnung selbst steht in TopicTasksState — das Partial
  # braucht sie auf dem Stapel-Restore-Pfad OHNE Controller (siehe dort).
  # Hier bleibt die Zuweisungsschicht: Die Ivar-Namen sind der View-Vertrag.
  # `lese_listen_parameter` entfällt, weil der State sort/dir/q selbst liest
  # — und zwar mit den gemerkten Einstellungen, die es nicht kennt.
  def load_topic_show_lists
    listen_einstellungen_merken!
    state = TopicTasksState.new(topic: @topic, params: params, actor: current_actor)
    @sort               = state.sort
    @dir                = state.dir
    @q                  = state.q
    @filter_priority    = state.priority
    @filter_tag         = state.tag
    @filter_assignee_id = state.assignee_id
    @task_status        = state.task_status
    @show_done          = state.show_done
    @nur_stapel         = state.nur_stapel
    @next_step_task     = state.next_step_task
    @open_tasks         = state.open_tasks
    @done_tasks         = state.done_tasks
  end

  # #1853 (Hans, Punkt 1): „Wenn man auf dem Aufgabenreiter auf der
  # Thema-Card Einstellungen zur Anzeige/Filter macht, dann den Stack
  # wechselt und später wieder zurückkommt, sind die Einstellungen wieder
  # zurückgesetzt."
  #
  # Bringt die Anfrage Einstellungen mit, ist das ab jetzt die Sicht dieser
  # Karte. Nur dann wird geschrieben — eine Anfrage ohne solche Parameter
  # (der Stapel-Restore) darf die gemerkte Sicht nicht leeren.
  #
  # Nicht in der Vorschau (#602): Dort sieht ein Admin fremde Listen und
  # würde in fremde Vorlieben schreiben.
  #
  # Und nicht beim Prefetch (#2065): Turbo holt die Adresse eines Links schon
  # beim Zeigen vorab. Die Umschalter tragen in ihrer Adresse den NÄCHSTEN
  # Zustand — vorab geholt, merkte sich der Server also genau den Zustand,
  # den der Nutzer nicht gewählt hatte. Siehe ApplicationController#prefetch?.
  def listen_einstellungen_merken!
    return if @topic.nil? || current_actor.nil? || previewing? || prefetch?
    return unless TopicTasksState.parameter_dabei?(params)

    karte = TopicTasksState.karte(@topic)
    werte = TopicTasksState.werte_aus(params, actor: current_actor, topic: @topic)
    return if werte == current_actor.pref_listen_einstellungen(karte)

    current_actor.update_preferences("listen_einstellungen" => { karte => werte })
  end
end
