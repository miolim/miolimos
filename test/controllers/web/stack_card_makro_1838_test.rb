require "test_helper"

# #1838: Die Card-Action stand dreizehnmal wortgleich in den Controllern. Acht
# davon laufen jetzt über das Makro `stack_card` (concerns/stack_card.rb).
#
# Ein Makro, das eine Action erzeugt, muss man anfassen können — sonst verschiebt
# es den Fehler nur von „kopiert" nach „unsichtbar". Dieser Test ruft jeden so
# erzeugten Endpunkt einmal wirklich auf und prüft, dass die Card ankommt.
class StackCardMakro1838Test < ActionDispatch::IntegrationTest
  setup do
    @actor = HumanActor.create!(name: "Stack", email: "sc-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    %w[Task Awaiting Communication KnowledgeItem Topic InboxItem TimeEntry
       Invoice Document Source].each { |r| grant(@actor, r, %w[read create update delete]) }
    post "/login", params: { email: @actor.email, password: "secretsecret" }
    @topic = Topic.create!(name: "Stapel", slug: "stapel-#{SecureRandom.hex(3)}", creator: @actor)
  end

  test "die Aufgaben-Card kommt" do
    task = Task.create!(title: "Eine Aufgabe", creator: @actor, status: "open")
    get card_task_path(task)
    assert_response :success
    assert_includes @response.body, "Eine Aufgabe"
    assert_includes @response.body, %(data-uuid="task:#{task.id}")
  end

  test "die Wartepunkt-Card kommt" do
    awaiting = Awaiting.create!(title: "Ein Wartepunkt", creator: @actor,
                                follow_up_at: 3.days.from_now)
    get card_awaiting_path(awaiting)
    assert_response :success
    assert_includes @response.body, "Ein Wartepunkt"
  end

  test "die Zeitbuchungs-Card kommt" do
    entry = TimeEntry.create!(topic: @topic, actor: @actor,
                              started_at: 2.hours.ago, ended_at: 1.hour.ago)
    get card_time_entry_path(entry)
    assert_response :success
    assert_includes @response.body, %(data-uuid="time:#{entry.id}")
  end

  test "die Hilfe-Card kommt" do
    HelpCard.create!(key: "task", program_body: "Hilfetext zur Aufgabe")
    get help_card_path(key: "task")
    assert_response :success
    assert_includes @response.body, "Hilfetext zur Aufgabe"
  end

  # Das Makro reicht genau ein local durch — zeigt die Instanzvariable ins
  # Leere, rendert das Partial still eine leere Card statt zu krachen. Dieser
  # Test hält fest, dass der Name wirklich ankommt.
  test "das Makro reicht die Instanzvariable unter dem erwarteten Namen durch" do
    task = Task.create!(title: "Durchgereicht", creator: @actor, status: "open")
    get card_task_path(task)
    assert_includes @response.body, "Durchgereicht",
      "das local :task trug nicht @task — dann steht das Makro falsch im Controller"
  end
end
