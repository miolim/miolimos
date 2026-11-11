# #564: Live-Broadcasts der Antworten — aus knowledge_item.rb extrahiert
# (reiner Code-Move von #232/#473). Bewusst synchron (kein broadcast_later):
# die Renders sind klein und die Reihenfolge bleibt deterministisch.
class KnowledgeItem < ApplicationRecord
  module ReplyBroadcasts
    extend ActiveSupport::Concern

    included do
      # #232 Phase 1 (B): Live-Updates fuer Antworten. Greift sowohl bei
      # Hans' Web-Replies als auch bei API-Replies, weil es am Modell-Commit
      # haengt. Entwuerfe (published_at nil) broadcasten NICHT — sie sind
      # nur fuer den Autor sichtbar.
      after_create_commit  :broadcast_reply_live,         if: :reply?
      after_update_commit  :broadcast_reply_live,         if: :reply?
      after_destroy_commit :broadcast_reply_live_destroy, if: :reply?
    end

    private

    # #232 (Hans, 2026-06-01): Live-Updates fuer Antworten OHNE Full-Page-
    # Morph — gezieltes Frame-Reload. Der Broadcast ersetzt NUR den Replies-
    # Listen-turbo-frame durch einen leeren src-Frame; jede offene Session
    # holt das Listen-Fragment per GET nach und rendert es mit IHREM
    # current_actor — viewer-korrekt (editable?, eigene Drafts, Reihenfolge).
    # Reload statt Append => idempotent: kein Duplikat, kein Autor-Skip noetig.
    def broadcast_reply_live
      return if published_at.nil?
      broadcast_reply_frame_reload
    end

    def broadcast_reply_live_destroy
      broadcast_reply_frame_reload
    end

    def broadcast_reply_frame_reload
      target = parent
      return unless target
      helpers = Rails.application.routes.url_helpers
      # #2278 R3: Ziel-ids sind die des direkten Elternteils; GESENDET wird an
      # die Wurzel des Gesprächs (Aufgabe bzw. oberster Wissenseintrag — deren
      # Card abonniert turbo_stream_from) und, falls die Eltern-Antwort selbst
      # als Card offen ist, auch an sie. Vorher ging eine Antwort in einem
      # Nebenfaden nur an die Eltern-Antwort, die in der Aufgabe niemand
      # abonniert: andere offene Fenster sahen sie nicht.
      empfaenger = [faden_wurzel, target].compact.uniq

      if bezug_anker.present?
        # #2278 R3: Antwort an einer markierten Stelle — eigener Faden mit
        # eigener Liste und eigenem Zähler; der Hauptstrom bleibt unberührt.
        schluessel = "#{KnowledgeItem.faden_schluessel(target)}_#{bezug_anker}"
        frame_id = "stelle_liste_#{schluessel}"
        src      = target.is_a?(Task) ? helpers.task_replies_path(target, anker: bezug_anker)
                                      : helpers.knowledge_item_replies_path(target.uuid, anker: bezug_anker)
        count_id = "stelle_zahl_#{schluessel}"
        count    = KnowledgeItem.antworten_an(target).where(bezug_anker: bezug_anker)
                                .where.not(published_at: nil).count
      else
        case parent_type
        when "Task"
          frame_id = "task_replies_list_frame_#{target.id}"
          src      = helpers.task_replies_path(target)
          count_id = "task_replies_count_#{target.id}"
        when "KnowledgeItem"
          frame_id = "knowledge_replies_list_frame_#{target.uuid}"
          src      = helpers.knowledge_item_replies_path(target.uuid)
          count_id = "knowledge_replies_count_#{target.uuid}"
        else
          return
        end
        count = KnowledgeItem.antworten_an(target).where(bezug_anker: nil)
                             .where.not(published_at: nil).count
      end

      empfaenger.each do |an|
        # 1) Listen-Frame zum viewer-eigenen Reload anstossen.
        #    #473 (Hans, 2026-06-02): targets (CSS, querySelectorAll) statt
        #    target (getElementById, nur 1. Treffer) — dieselbe Aufgabe kann
        #    MEHRFACH im Stack offen sein. targets trifft alle Instanzen.
        broadcast_replace_to an, targets: "##{frame_id}",
          partial: "shared/replies_lazy_frame", locals: { frame_id: frame_id, src: src }
        # 2) Count gezielt aktualisieren (veroeffentlichte Anzahl, viewer-agnostisch).
        broadcast_update_to an, targets: "##{count_id}", html: (count.positive? ? "· #{count}" : "")
      end

      broadcast_nebenfaeden_feed(empfaenger, helpers) if count <= 1 && faden_antwort?
    end

    # #2321: Ein Faden ist neu entstanden (erste Antwort) oder verschwunden
    # (letzte gelöscht) — dann fehlt er in einer offenen Nebenfäden-Card bzw.
    # steht dort zu viel. Deren Liste lädt sich nach (viewer-eigen, wie die
    # Antwortlisten). Antworten in einem bestehenden Faden brauchen das nicht:
    # die lädt die Liste des Fadens selbst nach.
    def broadcast_nebenfaeden_feed(empfaenger, helpers)
      wurzel = faden_wurzel
      return unless wurzel.is_a?(Task) || wurzel.is_a?(KnowledgeItem)
      frame_id = "nebenfaeden_feed_#{KnowledgeItem.faden_schluessel(wurzel)}"
      src = wurzel.is_a?(Task) ? helpers.feed_task_replies_path(wurzel)
                               : helpers.feed_knowledge_item_replies_path(wurzel.uuid)
      empfaenger.each do |an|
        broadcast_replace_to an, targets: "##{frame_id}",
          partial: "shared/replies_lazy_frame", locals: { frame_id: frame_id, src: src }
      end
    end

    # Steht diese Antwort in einem Faden (an einer Stelle oder unter einer
    # Antwort) statt im Hauptstrom?
    def faden_antwort? = bezug_anker.present? || parent_type == "KnowledgeItem" && parent&.reply?
  end
end
