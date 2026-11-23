# #2443 (Hans): Auswahllisten für die Filter „Zugewiesen" und „Erstellt von"
# hinter dem Filter-Symbol. Hauptliste und Themen-Reiter bauen sie beide —
# deshalb stehen sie einmal hier statt in jedem Partial.
module TaskFilterHelper
  # Werte wie in TaskQuery#apply_assignee / TopicTasksState#mit_zuweisung:
  # leer = ich + unzugewiesen, "others", "all", sonst eine Actor-Id.
  # „Andere" steht mit drin, weil der Umschalter in der Kopfzeile diesen Wert
  # setzen kann — fehlte er hier, zeigte die Auswahl den ersten Eintrag an
  # und ein Absenden des Formulars stellte die Zuweisung still zurück.
  def task_filter_assignee_options
    [ [ t("tasks.all_assignees"), "" ],
      [ t("tasks.assignee_others"), "others" ],
      [ t("tasks.assignee_all"), "all" ] ] + task_filter_actors
  end

  # leer = kein Filter (Task.erstellt_von), sonst eine Actor-Id.
  def task_filter_creator_options
    [ [ t("tasks.all_creators"), "" ] ] + task_filter_actors
  end

  private

  def task_filter_actors
    @task_filter_actors ||= Actor.active.order(:name).pluck(:name, :id).map { |n, i| [ n, i.to_s ] }
  end
end
