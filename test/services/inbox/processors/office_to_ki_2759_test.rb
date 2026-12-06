require "test_helper"

# #2759 (Hans: „Nur a) bitte"): Word/Excel/PowerPoint aus dem Eingang per
# MarkItDown als Markdown-KI. Vorher starb MarkdownToKi am Binärinhalt.
# Die Probedateien unter fixtures/files/office sind synthetisch.
class OfficeToKi2759Test < ActiveSupport::TestCase
  OFFICE = Rails.root.join("test/fixtures/files/office")

  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-office-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    grant(@hans, "KnowledgeItem", %w[read create update])
  end

  def eintrag(datei, title: "Probe #{SecureRandom.hex(2)}")
    InboxItem.create!(creator: @hans, source_kind: "upload", external_path: OFFICE.join(datei).to_s,
                      title: title, payload: { "original_filename" => datei })
  end

  def ohne_markitdown
    alt = OfficeMarkdown.method(:programm)
    OfficeMarkdown.define_singleton_method(:programm) { nil }
    yield
  ensure
    OfficeMarkdown.define_singleton_method(:programm, alt)
  end

  test "Office-Dateien gehen an OfficeToKi, nicht an MarkdownToKi; Vorschlag office_to_ki" do
    %w[probe.docx probe.xlsx probe.pptx].each do |datei|
      item = eintrag(datei)
      assert Inbox::Processors::OfficeToKi.applies?(item), datei
      refute Inbox::Processors::MarkdownToKi.applies?(item), datei
      assert_equal "office_to_ki", item.suggested_processor_kind, datei
    end
    refute Inbox::Processors::OfficeToKi.applies?(
      InboxItem.new(source_kind: "upload", external_path: "/x/notiz.md", payload: {}))
    assert_includes InboxItem::UPLOAD_ACCEPT, ".docx"
  end

  test "Excel wird zur Markdown-Tabelle in einer Notiz-KI, Themen geerbt" do
    skip "MarkItDown nicht installiert" unless OfficeMarkdown.available?
    with_isolated_miolimos_base do
      topic = Topic.create!(name: "Office", slug: "office-#{SecureRandom.hex(3)}", creator: @hans)
      item = eintrag("probe.xlsx", title: "Termine Probe")
      item.topics << topic

      assert Inbox::Processors::OfficeToKi.run(item, actor: @hans), item.reload.error_message
      ki = KnowledgeItem.find_by!(title: "Termine Probe")
      assert_equal "note", ki.item_type
      inhalt = File.read(FileProxy::BASE_PATH.join(ki.file_path))
      assert_includes inhalt, "| Erika Muster | 01.02.2026 |"
      assert_includes inhalt, "Umgewandelt aus probe.xlsx"
      assert_equal [topic.id], ki.topics.pluck(:id)
    end
  end

  test "Word und PowerPoint: Text kommt an; gleicher Titel bekommt eine Nummer" do
    skip "MarkItDown nicht installiert" unless OfficeMarkdown.available?
    with_isolated_miolimos_base do
      assert Inbox::Processors::OfficeToKi.run(eintrag("probe.docx", title: "Brief"), actor: @hans)
      assert Inbox::Processors::OfficeToKi.run(eintrag("probe.pptx", title: "Brief"), actor: @hans)
      assert_includes File.read(FileProxy::BASE_PATH.join(KnowledgeItem.find_by!(title: "Brief").file_path)),
                      "Synthetischer Probebrief"
      assert_includes File.read(FileProxy::BASE_PATH.join(KnowledgeItem.find_by!(title: "Brief (2)").file_path)),
                      "# Probefolie"
    end
  end

  test "ohne MarkItDown: Eintrag scheitert mit klarer Meldung, keine leere KI" do
    ohne_markitdown do
      item = eintrag("probe.docx", title: "Ohne Werkzeug")
      refute Inbox::Processors::OfficeToKi.run(item, actor: @hans)
      assert_equal "failed", item.reload.status
      assert_includes item.error_message, "nicht installiert"
      assert_nil KnowledgeItem.find_by(title: "Ohne Werkzeug")
    end
  end
end
