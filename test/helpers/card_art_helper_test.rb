require "test_helper"

# #2849 (aus immoOS #1924 übernommen): Jede Detail-Card nennt ihre Art in der
# ersten Zeile; Listen-Cards nicht — sie tragen dort ihren Namen.
class CardArtHelperTest < ActionView::TestCase
  include HilfeHelper
  include CardArtHelper

  test "Detail-Card liefert Name und Symbol ihrer Art" do
    art = card_art("task:7")
    assert_equal I18n.t("hilfe.arten.task"), art[:name]
    assert_equal "tasks", art[:icon]
  end

  test "Art-Name folgt dem Präfix der Stack-Kennung" do
    { "src:quelle-1" => "src", "time:3" => "time", "invoiceline:4" => "invoiceline",
      "bankledger:2" => "bankledger", "topicprops:projekt" => "topicprops" }.each do |id, art|
      assert_equal I18n.t("hilfe.arten.#{art}"), card_art(id)&.dig(:name), id
    end
  end

  test "Listen, Hilfe, Einstellungen und PDF haben keine Art-Zeile" do
    %w[list:invoices list:topic:projekt help:task settings:general settingssub:users:5:edit pdfcard:9].each do |id|
      assert_nil card_art(id), id
    end
  end

  test "jede Art mit Symbol hat in beiden Sprachen einen Namen" do
    CardArtHelper::CARD_ART_ICONS.each_key do |art|
      %i[de en].each do |loc|
        assert I18n.exists?("hilfe.arten.#{art}", loc), "hilfe.arten.#{art} fehlt (#{loc})"
      end
    end
  end

  test "Wissens-Card nennt ihre Unterart statt Wissenseintrag" do
    art = card_art(SecureRandom.uuid, ki_typ: "person")
    assert_equal I18n.t("knowledge.item_types.person"), art[:name]
    assert_equal "user", art[:icon]
    assert_equal I18n.t("hilfe.arten.ki"), card_art(SecureRandom.uuid)[:name]
  end
end
