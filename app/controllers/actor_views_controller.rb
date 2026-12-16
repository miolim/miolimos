# #160: User-History — POST-Endpoint, an den der view-tracker-Stimulus-
# Controller die View-Pings schickt. Antwort hält sich klein (JSON ok)
# damit der sendBeacon-Pfad schnell zurückkommt.
class ActorViewsController < ApplicationController
  # Tracker-POSTs sind low-stakes (eigener Actor stempelt eigene Views).
  # CSRF-Skip erlaubt sendBeacon ohne separate Token-Holerei beim
  # Page-Unload.
  skip_before_action :verify_authenticity_token, only: [:create]

  def create
    type = params[:viewable_type].to_s
    unless ActorView::TRACKABLE_TYPES.include?(type)
      head :unprocessable_entity and return
    end

    # #160 Phase 5: viewable_id ist seit der Mixed-PK-Migration ein
    # String — Task/Topic/Source/Awaiting senden int-Strings, Knowledge-
    # Item sendet UUIDs.
    id = params[:viewable_id].to_s.strip
    head :unprocessable_entity and return if id.blank?

    # #2167 (gemeldet von immoos_builder aus #2164, der Fehler steckt im Code
    # von #1974): Gestempelt wird nur, was der Actor sehen DARF. Vorher prüfte
    # die Aktion bloß die Art und dass die Kennung nicht leer ist — ein
    # Mitglied konnte also mit fremder Kennung stempeln und bekam den Titel
    # jeder privaten Aufgabe in seine Zuletzt-Leiste geliefert. Weil der
    # CSRF-Schutz hier ausgesetzt ist (sendBeacon), ging das sogar ohne Token.
    # 404 statt 403: „gibt es nicht" und „darfst Du nicht" müssen nach außen
    # dasselbe sein, sonst bleibt ein Existenz-Orakel übrig.
    klass = type.constantize
    unless Sichtbarkeit.sichtbar?(klass.find_by(klass.primary_key => id), current_actor)
      head :not_found and return
    end

    view = ActorView.upsert_for!(
      actor:         current_actor,
      viewable_type: type,
      viewable_id:   id,
      duration_ms:   params[:duration_ms].to_i,
      was_edited:    ActiveModel::Type::Boolean.new.cast(params[:was_edited]) || false,
      session_token: params[:session_token].presence
    )
    render json: { id: view.id, duration_ms: view.duration_ms, was_edited: view.was_edited }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # #2846 (aus immoOS #1977 R1; Hans dort): „Wenn man ein neues Grundstück in der Liste
  # auswählt, wird die Liste in der Sidebar nicht automatisch aktualisiert."
  # Die Leiste wird nur beim Seitenaufbau gerendert, eine Card öffnet sich im
  # Stapel ohne Seitenwechsel. Der view-tracker lädt deshalb nach einem neuen
  # Stempel jede Zuletzt-Liste über diesen Endpunkt nach (Frame-Antwort).
  def zuletzt
    render partial: "shared/sidebar_recent_frame", layout: false, locals: { token: params[:token].to_s }
  end

  # #2962: Inhalt des Untermenüs eines Leisten-Eintrags. Unbekannter Eintrag
  # = leerer Rahmen, keine Fehlerseite (die Leiste darf nicht zerbrechen).
  def untermenue
    render partial: "shared/sidebar_untermenue_liste", layout: false, locals: { eintrag: params[:eintrag].to_s }
  end

  private

  # ActorView ist eine Self-Service-Resource — jeder authentifizierte
  # Actor darf seine eigenen Views stempeln. Wir hängen die Capability
  # an "Actor" (read/update), nicht an die jeweilige Entität.
  def controller_resource_type
    "Actor"
  end

  def controller_action_to_capability
    "update"
  end
end
