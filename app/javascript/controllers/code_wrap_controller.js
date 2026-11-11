import { Controller } from "@hotwired/stimulus"

// #2320 (Hans): Umbruch-Knopf an Codeblöcken (sitzt neben „Code kopieren",
// gerendert von KnowledgeMarkdown::CodeCopyRenderer). Die Wahl gilt für alle
// Codeblöcke und bleibt: Quelle der Wahrheit ist das Cookie `code_wrap`, das
// der Server in die Klasse `code-umbruch` auf <html> übersetzt
// (ApplicationHelper#html_klassen) — gleiches Muster wie theme_controller
// (#772), damit die Wahl Morphs übersteht und kein Flackern entsteht. Der
// Klick setzt das Cookie und spiegelt die Klasse sofort.
export default class extends Controller {
  toggle(event) {
    event.preventDefault()
    const an = !document.documentElement.classList.contains("code-umbruch")
    document.documentElement.classList.toggle("code-umbruch", an)
    document.cookie = `code_wrap=${an ? "1" : "0"}; path=/; max-age=31536000; samesite=lax`
  }
}
