require "test_helper"

# #2295 (Testaudit): Jede Themen-Card hat ZWEI Wege — `list_card?tab=` mit den
# Controller-Ladern und der Stapel-Wiederaufbau `?stack=list:topic:<slug>:<tab>`
# (BladeStackLoader), der das Partial OHNE Lader rendert. Was dort das Partial
# nicht selbst nachrechnet, fehlt. Diese Lücke ist zweimal durchgerutscht
# (#1853 Aufgaben-Filter, #2284 Agenten-Reiter: „kein Agent zuständig"). Dieser
# Test rendert jeden Reiter über beide Wege mit einem Kennwort-Eintrag — ein
# neuer Reiter ohne Fallback fällt hier auf, nicht erst bei Hans.
class TopicReiterBeideWege2295Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2295-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task KnowledgeItem Actor Source Communication Awaiting TimeEntry Event].each do |r|
      grant(@hans, r, %w[read create update delete])
    end
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @topic = create_topic(creator: @hans, name: "Beide Wege")
    @agent = AgentActor.create!(name: "Wegebot", email: "wb-#{SecureRandom.hex(3)}@t.local", active: true, description: "x")
    @topic.update!(default_agent: @agent)
  end

  # Je Reiter: ein Eintrag mit Kennwort, das in der Anzeige stehen muss.
  def kennwort_fuer(tab)
    s = "KENNWORT#{SecureRandom.hex(3).upcase}"
    case tab
    when "tasks"
      t = Task.create!(title: s, creator: @hans, assignee: @hans, status: "open"); TaskTopic.create!(task: t, topic: @topic, position: 1)
    when "agent"
      t = Task.create!(title: s, creator: @hans, assignee: @agent, status: "open"); TaskTopic.create!(task: t, topic: @topic, position: 1)
    when "knowledge"
      FileProxy.create(actor: @hans, title: s, item_type: :note, content: "x", topics: [@topic.slug])
    when "persons"
      FileProxy.create(actor: @hans, title: s, item_type: :person, content: "x", topics: [@topic.slug])
    when "discussion"
      FileProxy.create(actor: @hans, title: s, item_type: :note, content: "@#{@hans.name} bitte lesen", topics: [@topic.slug])
    when "sources"
      src = Source.create!(title: s, csl_type: "article-journal", creator: @hans); SourceTopic.create!(source: src, topic: @topic, relevance: "relevant")
    when "subtopics"
      create_topic(creator: @hans, name: s).update!(parent_topic: @topic)
    when "waiting"
      a = Awaiting.create!(creator: @hans, title: s, follow_up_at: Date.today + 1); AwaitingTopic.create!(awaiting: a, topic: @topic)
    when "communications"
      c = Email.create!(direction: "inbound", subject: s, sent_at: Time.current, external_id: SecureRandom.hex(8)); CommunicationTopic.create!(communication: c, topic: @topic)
    when "kalender"
      # Mitte des laufenden Monats: der Reiter zeigt nur diesen Monat (mit +1 Tag
      # schlug der Test am Monatsletzten fehl, #2588-Deploy 30.11.).
      Event.create!(title: s, starts_at: Time.current.beginning_of_month + 14.days + 12.hours, topic: @topic, creator: @hans)
    end
    s
  end

  REITER = %w[tasks agent knowledge persons discussion sources subtopics waiting communications kalender].freeze

  REITER.each do |tab|
    test "Reiter #{tab}: Stapel-Wiederaufbau zeigt dasselbe wie list_card" do
      with_isolated_miolimos_base do
        s = kennwort_fuer(tab)
        get "/topics/#{@topic.slug}/list_card", params: { tab: tab }
        assert_response :success
        assert_includes @response.body, s, "list_card?tab=#{tab} zeigt den Eintrag nicht — Fixture prüfen"

        get "/dashboard", params: { stack: "list:topic:#{@topic.slug}:#{tab}" }
        assert_response :success
        assert_includes @response.body, s,
                        "?stack=list:topic:…:#{tab} rendert ohne Controller-Lader — das Partial braucht einen Fallback (vgl. #1853/#2284)"
      end
    end
  end
end
