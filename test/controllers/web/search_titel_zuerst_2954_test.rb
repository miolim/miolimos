require "test_helper"

# #2954 (Hans): „Suche nach ‚Marc‘ findet die Notiz nicht." Sie stand im
# Dropdown, aber unter acht Nachrichten, die das Wort nur im Text tragen —
# unterhalb des sichtbaren Teils. Sammlungen mit einem Titeltreffer rücken im
# Dropdown deshalb nach oben; sonst bleibt die feste Reihenfolge.
class SearchTitelZuerst2954Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2954-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    grant(@hans, "KnowledgeItem", %w[read create update delete])
    grant(@hans, "Task",          %w[read create update delete])
    grant(@hans, "Communication", %w[read create update delete])
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    thema = Topic.create!(name: "Postfach", creator: @hans, slug: "post-2954-#{SecureRandom.hex(2)}")
    2.times do |i|
      comm = Communication.create!(direction: "inbound", subject: "Abrechnung #{i}",
                                   body: "Gruß an Zebrafink und die anderen",
                                   external_id: "z-#{SecureRandom.hex(4)}", sent_at: Time.current)
      CommunicationTopic.create!(communication: comm, topic: thema)
    end
  end

  def reihenfolge
    # Nur das Dropdown — die Seitenleiste des Layouts trägt dieselben Wörter.
    dropdown = response.body[response.body.index("data-such-marke-text")..]
    [:communications, :knowledge_items].index_with { |s| dropdown.index(I18n.t("search.sections.#{s}")) }
  end

  test "Wissen mit Titeltreffer steht vor Nachrichten, die das Wort nur im Text haben" do
    with_isolated_miolimos_base do
      FileProxy.create(actor: @hans, title: "Ansprache Zebrafink", item_type: :note,
                       content: "Notiz", topics: [], contacts: [], tags: [])
      get "/search", params: { q: "Zebrafink" }
      assert_response :success
      pos = reihenfolge
      assert pos.values.all?, "beide Sammlungen im Dropdown: #{pos.inspect}"
      assert_operator pos[:knowledge_items], :<, pos[:communications]
    end
  end

  test "ohne Titeltreffer bleibt die feste Reihenfolge" do
    with_isolated_miolimos_base do
      FileProxy.create(actor: @hans, title: "Vogelnotiz", item_type: :note,
                       content: "Ein Zebrafink im Text", topics: [], contacts: [], tags: [])
      get "/search", params: { q: "Zebrafink" }
      pos = reihenfolge
      assert pos.values.all?, "beide Sammlungen im Dropdown: #{pos.inspect}"
      assert_operator pos[:communications], :<, pos[:knowledge_items]
    end
  end

  test "Titeltreffer zählt am Wortanfang, nicht mitten im Wort" do
    helper = ApplicationController.helpers
    assert helper.search_titel_treffer?("Ansprache Marc Ohrendorf", ["marc"])
    assert helper.search_titel_treffer?("Marcel Muster", ["marc"])
    assert_not helper.search_titel_treffer?("Demarco", ["marc"])
  end
end
