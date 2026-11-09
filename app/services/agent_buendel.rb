# #1920 (Hans): „Inhalt der Card ist dann dasselbe, was auf dem Dashboard
# steht; ich kann von dort also den Agenten neu anstoßen und die offenen
# Aufgaben, Kommentare und den Verlauf sehen."
#
# Die Rechnung dahinter lag im DashboardController und baute die Bündel für
# ALLE Agenten in einem Zug — mit vorgeladenen Abfragen, damit es eine Abfrage
# pro Sache bleibt und nicht eine pro Agent. Für den Reiter einer Themen-Card
# braucht es dieselbe Rechnung für EINEN Agenten, auf ein Thema gefiltert.
# Deshalb hier, mit zwei Einstiegstüren und einem gemeinsamen Kern.
#
# Ein Bündel ist das, was dashboard/_agent_section.html.erb erwartet:
#   { agent:, tasks:, unread:, activity:, ausserhalb: }
#
# `ausserhalb` ist neu (#1920): Auf einer Themen-Card zeigt der Reiter nur die
# Aufgaben DIESES Themas — die Card sagt im Kopf „dieses Thema", und alles
# andere steht schon im Dashboard. Die Zahl nennt, wie viele Aufgaben der Agent
# darüber hinaus offen hat, damit die Beschränkung sichtbar ist und nicht wie
# ein Verlust aussieht. Ohne Thema ist sie 0.
class AgentBuendel
  # Reply-KI in eine Struct packen, die das Partial erwartet (.task, .id,
  # .created_at, .body). Struct statt Hash, damit `group_by(&:task)` geht.
  ReplyEintrag = Struct.new(:reply, :task, :id, :body, :created_at, keyword_init: true)

  class << self
    # Alle Agenten, die aufs Dashboard gehören.
    def fuer_dashboard(betrachter:)
      agenten = AgentActor.where(active: true, show_in_dashboard: true).order(:name).to_a
      baue(agenten, betrachter: betrachter, thema: nil)
    end

    # Ein Agent, optional auf ein Thema beschränkt (#1920).
    def fuer_agenten(agent, betrachter:, thema: nil)
      return nil if agent.nil?
      baue([ agent ], betrachter: betrachter, thema: thema).first
    end

    # #2284: Der Agenten-Reiter eines Themas — EINE Stelle für den Controller-
    # Lader (list_card/show) UND den Fallback im Partial, den der Stapel-
    # Wiederaufbau (?stack=list:topic:<slug>:agent) ohne Lader rendert.
    def fuer_thema(thema, betrachter:)
      fuer_agenten(thema.default_agent, betrachter: betrachter, thema: thema)
    end

    private

    def baue(agenten, betrachter:, thema:)
      return [] if agenten.empty?

      reply_enum = KnowledgeItem.item_types[:reply]
      # #393 Iter 2: ActorView.viewable_id ist varchar (polymorph für Task-IDs
      # UND KI-UUIDs), die Map kommt deshalb mit String-Schlüsseln. Mit der
      # int-id nachgeschlagen wäre die Antwort immer nil, und ALLE Antworten
      # blieben dauerhaft ungelesen.
      letzte_sicht = ActorView.where(actor_id: betrachter.id, viewable_type: "Task")
                              .group(:viewable_id).maximum(:viewed_at)

      # #457: Gesamtzahl ALLER veröffentlichten Antworten je Aufgabe — für das
      # „(##)" im Verlauf. Zählt alle Autoren, nicht nur den Agenten.
      antwort_zahlen = KnowledgeItem
                         .where(item_type: reply_enum, parent_type: "Task")
                         .where.not(published_at: nil)
                         .group(:parent_id_int).count

      antworten = KnowledgeItem
                    .where(item_type: reply_enum, parent_type: "Task",
                           creator_id: agenten.map(&:id))
                    .where.not(published_at: nil)
                    .includes(:creator)
                    .order(created_at: :desc)
                    .to_a

      # Aufgaben vorladen, damit das Partial title/topics rendern kann —
      # Antworten hängen über parent_id_int, nicht über eine Assoziation.
      aufgaben = Task.where(id: antworten.map(&:parent_id_int).uniq)
                     .includes(:topics, :assignee, :subtasks, :predecessors)
                     .index_by(&:id)

      # Die Aufgaben-Kennungen des Themas — einmal für alle Agenten.
      thema_aufgaben = thema ? TaskTopic.where(topic_id: thema.id).pluck(:task_id).to_set : nil

      agenten.map do |agent|
        offen = Task.open.without_template_tasks
                    .where(assignee_id: agent.id)
                    .includes(:topics, :assignee, :subtasks, :predecessors)
                    .order(created_at: :desc)
                    .to_a
        ausserhalb = 0
        if thema_aufgaben
          alle        = offen
          offen       = alle.select { |a| thema_aufgaben.include?(a.id) }
          ausserhalb  = alle.size - offen.size
        end

        meine = antworten.select { |r| r.creator_id == agent.id }
                         .filter_map { |r| verpacke(r, aufgaben) }
        meine = meine.select { |e| thema_aufgaben.include?(e.task.id) } if thema_aufgaben

        ungelesen = meine.select do |eintrag|
          gesehen = letzte_sicht[eintrag.task.id.to_s]
          gesehen.nil? || eintrag.reply.created_at > gesehen
        end

        # #457: je Aufgabe nur die jüngste Antwort, dazu ihre Gesamtzahl.
        # `meine` ist schon created_at-DESC, der erste je Gruppe ist der jüngste.
        verlauf = meine.group_by { |e| e.task.id }.values.map { |gruppe|
          { entry: gruppe.first,
            count: antwort_zahlen[gruppe.first.task.id] || gruppe.size }
        }.sort_by { |h| h[:entry].created_at }.reverse.first(30)

        { agent: agent, tasks: offen, unread: ungelesen,
          activity: verlauf, ausserhalb: ausserhalb }
      end
    end

    def verpacke(reply, aufgaben)
      aufgabe = aufgaben[reply.parent_id_int]
      return nil unless aufgabe
      ReplyEintrag.new(reply: reply, task: aufgabe, id: reply.uuid,
                       body: reply.body, created_at: reply.created_at)
    end
  end
end
