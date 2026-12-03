require "test_helper"

# #2692 (Hans: „Auf immoos haben wir alle Elemente mit Markern versehen"),
# übernommen aus immoOS #2389 (dort Hans: „… haben zum Beispiel nicht alle
# Felder Marker"). Der
# Beschriftungs-Modus nennt ein Feld genau, wenn seine Beschriftung den
# Übersetzungsschlüssel trägt (`data-i18n-key`). Ohne ihn sucht er über den
# sichtbaren Text — und der ist oft mehrdeutig („Betrag", „Buchung") oder gar
# nicht zu finden.
#
# In immoOS waren es 492, in miolimOS 356 Beschriftungen ohne Schlüssel, obwohl ihr ganzer Inhalt ein
# `<%= t("…") %>` ist — der Schlüssel stand also im Quelltext daneben. Dieser
# Wächter hält das fest: Eine neue Beschriftung dieser Bauform ohne Schlüssel
# fällt hier auf, nicht erst im Beschriftungs-Modus (Muster wie
# ui_button_wachter_test, #1672).
class BeschriftungSchluesselWachterTest < ActiveSupport::TestCase
  ATTR = /(?:[^<>]|<%=?(?:(?!%>).)*%>)*?/m
  MUSTER = %r{<(dt|th|label|summary|legend|h2|h3|h4|span)(\s#{ATTR})?>\s*<%= t\("([a-z0-9_.]+)"\) %>\s*</\1>}m

  # PDF-, Mail- und Portal-Ansichten haben keinen Beschriftungs-Modus.
  def betroffen?(pfad) = !pfad.match?(%r{/pdf/|mailer|/portal})

  test "#2692/#2389: jede Beschriftung, die nur aus t(\"…\") besteht, trägt ihren Schlüssel" do
    fehlt = Dir[Rails.root.join("app/views/**/*.erb")].select { |p| betroffen?(p) }.flat_map do |pfad|
      quelltext = File.read(pfad)
      quelltext.to_enum(:scan, MUSTER).filter_map do
        m = Regexp.last_match
        next if m[2].to_s.include?("i18n-key") || m[2].to_s.include?("i18n_key")

        zeile = quelltext[0...m.begin(0)].count("\n") + 1
        "#{pfad.delete_prefix("#{Rails.root}/")}:#{zeile} (#{m[3]})"
      end
    end
    assert_empty fehlt, "Beschriftung ohne data-i18n-key — bitte den Schlüssel als Attribut dazuschreiben:\n#{fehlt.join("\n")}"
  end

  test "das Muster erkennt die Bauform und lässt Beschriftungen mit Schlüssel in Ruhe" do
    ohne = %(<label class="x" for="a_<%= tx.id %>"><%= t("real_estate.bank.tx_amount") %></label>)
    mit  = %(<th data-i18n-key="a.b"><%= t("a.b") %></th>)
    satz = %(<p class="x"><%= t("a.b") %></p>)
    assert_match MUSTER, ohne
    assert_includes mit.match(MUSTER)[2].to_s, "i18n-key"
    assert_no_match MUSTER, satz
  end
end
