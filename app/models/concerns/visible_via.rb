# #602 S1: DER zentrale Sichtbarkeits-Baustein für Inhalte. Ein Modell
# deklariert einmal, WIE es an Topics hängt (Join-Tabelle oder direkte
# topic_id) und wem es "persönlich gehört" — daraus entsteht der
# visible_to(actor)-Scope:
#
#   sichtbar = eigenes Objekt (owner_columns)
#            ∪ hängt an einem für den Actor sichtbaren Topic
#
# Admins und Agenten sind ausgenommen (Actor#visibility_exempt?).
# Objekte OHNE Topic-Verknüpfung sieht nur der Eigentümer ("Privates").
# Die Topic-Sichtbarkeit selbst regelt Topic.visible_to (Mitgliedschaft,
# internal_public, Ersteller).
#
# #602 S2: Dazu der zentrale SCHREIB-Guard — sichtbar heißt nicht
# änderbar. Schreibbar ist ein Objekt für einen Member, wenn es ihm
# gehört (owner_columns) oder an einem Topic hängt, in dem er
# Bearbeiter/Verantwortlicher ist (Topic#writable_by?). Nur-Betrachter
# und intern-Öffentliches ohne Mitgliedschaft: lesen ja, schreiben nein.
# Der Guard sitzt als before_update/before_destroy am Modell — damit ist
# JEDER Web-Schreibpfad abgedeckt (Current.actor; Jobs/Konsole ohne
# Actor und Agenten/Admins passieren ungebremst). update_column/
# update_all umgehen Callbacks bewusst (interne Systempfade).
module VisibleVia
  extend ActiveSupport::Concern

  class_methods do
    # join:          Klassenname der Topic-Join-Tabelle (z.B. "TaskTopic")
    # join_fk:       Spalte der Join-Tabelle, die auf dieses Modell zeigt
    # primary_key:   Schlüssel dieses Modells (:id, bei KIs :uuid)
    # topic_column:  alternativ: direkte FK-Spalte (z.B. :topic_id)
    # owner_columns: Actor-Spalten, die "gehört mir" bedeuten
    def visible_via(join: nil, join_fk: nil, primary_key: :id,
                    topic_column: nil, owner_columns: [:creator_id])
      cfg = { join: join, join_fk: join_fk, primary_key: primary_key,
              topic_column: topic_column, owner_columns: owner_columns }
      class_attribute :visibility_config, instance_writer: false, default: cfg

      # #2295: Der Scope ruft eine Klassenmethode, damit ein Modell die Regel
      # ERWEITERN kann (KnowledgeItem: Antworten folgen ihrer Gesprächswurzel),
      # statt sie zu kopieren.
      scope :visible_to, ->(actor) { sichtbar_fuer(actor) }

      before_update  :enforce_visibility_write_guard
      before_destroy :enforce_visibility_write_guard
    end
  end

  class_methods do
    # Die Sichtbarkeitsregel als Relation: eigene Objekte (owner_columns) oder
    # Objekte in einem sichtbaren Thema. Admins/Agenten sehen alles.
    def sichtbar_fuer(actor)
      return all  if actor&.visibility_exempt?
      return none if actor.nil?
      cfg = visibility_config
      visible_topics = Topic.visible_to(actor).select(:id)
      conds = cfg[:owner_columns].map { |col| where(col => actor.id) }
      if cfg[:join]
        conds << where(cfg[:primary_key] => cfg[:join].constantize
                         .where(topic_id: visible_topics).select(cfg[:join_fk]))
      elsif cfg[:topic_column]
        conds << where(cfg[:topic_column] => visible_topics)
      end
      conds.reduce { |a, b| a.or(b) } || none
    end
  end

  # #1675: Dieselbe Frage wie der visible_to-Scope, am EINZELNEN Objekt —
  # für Controller, die ein Eltern- oder Zielobjekt aus der URL holen
  # (ApplicationController#find_visible!). Bewusst über den Scope gerechnet
  # und nicht nachgebaut: Es gibt genau eine Sichtbarkeitsregel. `unscoped`,
  # damit auch Papierkorb-Objekte ehrlich beantwortet werden.
  def visible_to?(actor)
    return true  if actor&.visibility_exempt?
    return false if actor.nil?
    pk = visibility_config[:primary_key]
    self.class.unscoped.visible_to(actor).exists?(pk => self[pk])
  end

  # Darf dieser Actor das Objekt ändern/löschen?
  def writable_by?(actor)
    return true if actor.nil? || actor.visibility_exempt?
    cfg = visibility_config
    return true if cfg[:owner_columns].any? { |col| self[col] == actor.id }
    linked_topic_ids =
      if cfg[:join]
        cfg[:join].constantize.where(cfg[:join_fk] => self[cfg[:primary_key]]).pluck(:topic_id)
      elsif cfg[:topic_column]
        [self[cfg[:topic_column]]].compact
      else
        []
      end
    return false if linked_topic_ids.empty?
    Topic.where(id: linked_topic_ids).any? { |t| t.writable_by?(actor) }
  end

  private

  def enforce_visibility_write_guard
    actor = Current.actor
    return if writable_by?(actor)
    raise AccessGate::Unauthorized,
          "#{actor.name} darf #{self.class.name} ##{self[self.class.primary_key]} nicht ändern (nur Betrachter)"
  end
end
