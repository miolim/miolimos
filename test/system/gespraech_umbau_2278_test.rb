require "application_system_test_case"

# #2278 Stufe 2/3 (Hans: „OK, dann bitte Stufe 2 und 3 ergänzen."): Gespräch
# im Browser umsortieren und gliedern.
class GespraechUmbau2278SystemTest < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Umbau-Probe", creator: @hans, assignee: @hans, status: :open)
    @a = antwort!("Antwort Alpha", 3.minutes.ago)
    @b = antwort!("Antwort Beta", 2.minutes.ago)
    @c = antwort!("Antwort Gamma", 1.minute.ago)
  end

  def antwort!(text, zeit)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text,
                         topics: [], contacts: [], tags: [])
    r.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id, published_at: zeit)
    r
  end

  def haupt = KnowledgeItem.replies_for(@task, viewer: @hans).map { |r| r.body.strip }

  def oeffnen = visit("/tasks?stack=task:#{@task.id}")

  def umbau_feld(reply)
    karte = find("#reply_#{reply.uuid}")
    karte.find("[data-ui-icon='antwort_umsortieren']", match: :first).click
    karte.find("[data-gespraech-umbau-target='feld']")
  end

  test "Antwort in den Nebenfaden einer anderen verschieben" do
    oeffnen
    assert_selector "#reply_#{@b.uuid}", wait: 10
    feld = umbau_feld(@b)
    ziel = feld.find("select[data-gespraech-umbau-target='ziel']")
    ziel.find("option[value='#{@a.uuid}']").select_option
    feld.click_on I18n.t("shared.reply.umbau.verschieben")
    assert_no_selector "#task_replies_list_#{@task.id} > #reply_#{@b.uuid}", wait: 10
    assert_equal ["Antwort Alpha", "Antwort Gamma"], haupt
    assert_selector "#knowledge_replies_count_#{@a.uuid}", text: "· 1", visible: :all
  end

  test "Abschnitt beginnen: Ueberschrift an der Antwort und in der Gliederung" do
    oeffnen
    assert_selector "#reply_#{@c.uuid}", wait: 10
    feld = umbau_feld(@c)
    feld.find("input[data-gespraech-umbau-target='abschnitt']").fill_in(with: "Neuer Teil")
    feld.click_on I18n.t("actions.save")
    assert_selector "#reply_#{@c.uuid} [data-abschnitt='Neuer Teil']", wait: 10
    assert_selector "nav[data-controller='abschnitte'] a", text: "Neuer Teil"
    assert_equal "Neuer Teil", @c.reload.abschnitt_titel
  end

  test "Nebenfaden befoerdern und zurueckholen" do
    GespraechUmbau.new(@task, actor: @hans).verschieben!(@c, ziel: @b)
    oeffnen
    zeile = find("#reply_#{@b.uuid} [data-gespraech-umbau-eltern-value='#{@b.uuid}']", visible: :all, wait: 10)
    accept_confirm do
      zeile.find("[data-ui-icon='nebenfaden_zurueckholen']", visible: :all).click
    end
    assert_selector "#task_replies_list_#{@task.id} > #reply_#{@c.uuid}", wait: 10
    assert_equal ["Antwort Alpha", "Antwort Beta", "Antwort Gamma"], haupt

    GespraechUmbau.new(@task, actor: @hans).verschieben!(@c.reload, ziel: @b.reload)
    oeffnen
    zeile = find("#reply_#{@b.uuid} [data-gespraech-umbau-eltern-value='#{@b.uuid}']", visible: :all, wait: 10)
    accept_prompt(with: "Eigene Frage") do
      zeile.find("[data-ui-icon='nebenfaden_befoerdern']", visible: :all).click
    end
    neu = nil
    Timeout.timeout(10) { sleep 0.1 until (neu = Task.find_by(title: "Eigene Frage")) }
    assert_equal @task.id, neu.parent_id
    assert_equal ["Antwort Gamma"], KnowledgeItem.replies_for(neu).map { |r| r.body.strip }
    assert_selector ".stack-card[data-uuid='task:#{neu.id}']", wait: 10
  end
end
