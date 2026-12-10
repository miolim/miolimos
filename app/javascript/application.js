// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import "lib/stack_card_scroll_preserve"
// #2282: Live-Nachladen der Antwortliste ohne leere Zwischenphase.
import "lib/frame_reload_in_place"
// #1604 (aus immoos #1591): Datumsfelder nehmen nur vierstellige Jahre.
import "lib/date_input_max"
// #2845 (aus immoOS #2359): Cursor ins erste Feld eines aufgeklappten Formulars, auch in Personenfelder (still)
import "lib/formular_fokus"
