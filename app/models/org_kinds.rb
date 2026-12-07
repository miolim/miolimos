# #2770 (Hans/cca_builder): Art einer Organisation — eine zweite Achse neben
# der Rechtsform (LegalForms). Ein Verbund ist der Art nach „verbund“, der
# Rechtsform nach „nicht rechtsfähig“; eine Hochschule ist der Art nach
# „hochschule“, der Rechtsform nach eine Körperschaft des öffentlichen Rechts.
# Darum ein eigenes Feld statt `legal_form` umzudeuten (der immoOS-Fork hängt
# an legal_form, siehe LegalForms.gdwe?).
module OrgKinds
  # #2813: projekt, internationale_organisation, aus_und_fortbildung ergänzt;
  # „sonstige" bleibt am Ende.
  OPTIONS = %w[behoerde gericht gremium arbeitsgruppe verbund konferenz netzwerk verband
               verein unternehmen hochschule aus_und_fortbildung forschungseinrichtung
               internationale_organisation stiftung projekt sonstige].freeze

  def self.valid?(value) = OPTIONS.include?(value.to_s)
end
