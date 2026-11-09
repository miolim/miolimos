require "test_helper"

# #2295 (Testaudit, Block b, gemessen): Löschen einer Antwort ließ ihren
# Nebenfaden verwaist zurück und die Datei liegen — der nächste Indexer-Lauf
# legte die gelöschte Antwort neu an. Hans: Kinder umhängen, nicht löschen.
class AntwortLoeschen2295Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans", password: "secretsecret")
    @mia  = create_human(name: "Mia", password: "secretsecret")
    [@hans, @mia].each { |u| CapabilityDefaults.grant_full!(u) }
    @task = create_task(creator: @hans, title: "Gespräch", status: :open, skip_default_assignee: true,
                        description: "Text mit ==gelb|Stelle==^ab12cd34 darin.")
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  def antwort!(actor, text, parent, anker: nil)
    r = FileProxy.create(actor: actor, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id } : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    r.update_columns(title: nil, published_at: Time.current, bezug_anker: anker, **sp)
    r
  end

  test "Kinder ruecken an die Stelle der geloeschten Antwort, Datei geht mit, Indexer holt nichts zurueck" do
    with_isolated_miolimos_base do
      a    = antwort!(@hans, "Eltern", @task)
      kind = antwort!(@mia, "Kind von Mia", a)
      enkel = antwort!(@hans, "Enkel", kind)
      datei = FileProxy::BASE_PATH.join(a.file_path)
      assert datei.exist?, "Vorbedingung: Datei der Antwort liegt vor"

      delete "/tasks/#{@task.id}/replies/#{a.uuid}"
      assert_response :redirect
      assert_not KnowledgeItem.unscoped.exists?(uuid: a.uuid)

      kind.reload
      assert_equal ["Task", @task.id], [kind.parent_type, kind.parent_id_int], "Kind hängt jetzt direkt an der Aufgabe"
      assert_equal @task, kind.faden_aufgabe
      assert_equal kind.uuid, enkel.reload.parent_uuid, "Enkel bleibt beim Kind"
      assert_includes KnowledgeItem.replies_for(@task).map(&:uuid), kind.uuid, "Kind steht im Hauptstrom"

      assert_not datei.exist?, "Datei der gelöschten Antwort ist weg"
      KnowledgeIndexer.run
      assert_not KnowledgeItem.unscoped.exists?(uuid: a.uuid), "Indexer hat die Antwort nicht wieder angelegt"
    end
  end

  test "an einer Stelle: Kinder uebernehmen die Stelle" do
    with_isolated_miolimos_base do
      a    = antwort!(@hans, "An der Stelle", @task, anker: "ab12cd34")
      kind = antwort!(@mia, "Nachfrage", a)
      delete "/tasks/#{@task.id}/replies/#{a.uuid}"
      kind.reload
      assert_equal ["Task", @task.id, "ab12cd34"], [kind.parent_type, kind.parent_id_int, kind.bezug_anker]
      assert_equal({ "ab12cd34" => 1 }, KnowledgeItem.stellen_zahlen(@task, viewer: @hans))
    end
  end

  test "Indexer legt aus einer Antwort-Datei ohne Datensatz nichts an, pflegt vorhandene aber weiter" do
    with_isolated_miolimos_base do
      a = antwort!(@hans, "Bleibt", @task)
      inhalt = File.read(FileProxy::BASE_PATH.join(a.file_path))
      fremd = inhalt.sub(a.uuid, SecureRandom.uuid)
      File.write(FileProxy::BASE_PATH.join("knowledge/notes/geist-#{SecureRandom.hex(3)}.md"), fremd)
      assert_no_difference -> { KnowledgeItem.unscoped.replies.count } do
        KnowledgeIndexer.run
      end
      assert KnowledgeItem.exists?(uuid: a.uuid)
    end
  end

  test "Aufgabe loeschen nimmt das ganze Gespraech mit, auch Nebenfaeden und Entwuerfe" do
    with_isolated_miolimos_base do
      a = antwort!(@hans, "Haupt", @task)
      b = antwort!(@mia, "Neben", a)
      c = antwort!(@hans, "Tiefer", b)
      entwurf = antwort!(@hans, "Entwurf", a); entwurf.update_columns(published_at: nil)
      uuids = [a, b, c, entwurf].map(&:uuid)
      Task.find(@task.id).destroy!
      assert_empty KnowledgeItem.unscoped.where(uuid: uuids), "keine verwaisten Antworten"
    end
  end
end
