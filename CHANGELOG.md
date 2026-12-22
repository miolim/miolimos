# Changelog

All notable changes to miolimOS are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Versions before the first public release carry a `0.MINOR.PATCH` number; while
the major version is `0`, the API and data model may still change between minor
versions. See [UPGRADING.md](UPGRADING.md) for how to move between versions.

## [Unreleased]

_Changes landing on `main` but not yet released are collected here. When a
release is cut, this section is renamed to the new version and a fresh
`Unreleased` is started — see [docs/releasing.md](docs/releasing.md)._

### Fixed

- Scrolling inside a card while part of it is still loading no longer jumps back to where the scroll position was when loading began (#3048).

## [0.8.2] - 2026-12-22

### ⚠️ Upgrade notes

- **Agents read more master data:** an agent that can write in at least one topic now reads people and organisations across all topics through the Operations API, not only those of its own topics (#2872). Other item types stay topic-bound. If an agent must not see your contacts, give it read access only.
- **Migration with data move:** `db:migrate` moves the PDF files of document attachments into their own table (`document_artifact_pdfs`, #2850). No manual step is needed; with many or large attachments, allow for extra time and free disk space, and back up the database first as usual.

### Added

- Sidebar entries for topics, tasks, knowledge, people, sources and waiting items show an arrow on hover that expands the ten most recently opened items of that kind underneath. The list loads when expanded, and the expanded state is remembered. Knowledge lists of recently opened items no longer include people and organisations, which have their own kind (#2962).
- Several files can be attached to a task at once: the attachment picker allows multiple selection (#2921).
- Agents that can write in at least one topic now read people and organisations across all topics in `GET /api/v1/knowledge_items` and `GET /api/v1/knowledge_items/:uuid` (#2872, following #2755: shared master data); other item types stay topic-bound, and `on_behalf_of` keeps the requester's strict view. New `GET /api/v1/knowledge_items/duplicates?item_type=person|organization` lists possible duplicates by the same rule as `find_or_create` (same type, title or alias equal ignoring case), overlapping pairs merged into one group, oldest first. `merge_into` takes a duplicate from a foreign topic into the target's topic first, like `find_or_create`.
- Operations API for letters (#2871): `POST/GET/PATCH /api/v1/documents` lets an agent prepare a letter (`kind: brief`) as a draft — subject, salutation, recipient, issuer, signer, body KI, date and topic; `GET /api/v1/documents/:id/pdf` returns an unsigned print preview. Finalising, signing and sending stay in the UI; a final document answers PATCH with 403 `locked`. Unresolvable fields answer 422 naming the field; topics must be writable by the agent.
- The open tab of a card is part of its stack address (`<uuid>.communication`,
  `list:time_entries.task`): reloading, a link, the history or logging in again
  open the card on that tab. The first tab is left out of the address, and
  switching tabs is not a history step (#2847, from immoOS #1691).
- Help mode on the H key: in every open card the spots its help talks about
  light up, even without an open help card; a click opens the help next to the
  card and jumps to that spot, the next click to the next mention. H or Esc
  leaves the mode (#2847, from immoOS #2547).
- The help card can be pinned (question mark in its toolbar, per browser tab):
  it then always stays the last card of the stack and explains the card next
  to it, following its tab; a card without help says so. Closing the help ends
  pinning (#2847, from immoOS #1722).
- Help texts can show pictures: `:bild:<name>:` displays
  `db/help/bilder/<name>.svg|png|jpg|webp` (served by `/help/bilder/<file>`
  without scripts; a click opens it full size). An unknown name stays as text
  (#2847, from immoOS #1738).

### Changed

- Letters to a person without a gender on record greet them by full name ("Guten Tag Erika Mustermann") instead of "Sehr geehrte Damen und Herren"; a custom salutation still wins (#3048, from immoOS #2906).
- Reply headers are one line: position, date and word count follow the author's name and wrap to a second line only when the card is too narrow (#3020).
- In the search dropdown, collections with a hit in a title now come first, ahead of collections that only match somewhere in the text; otherwise the fixed order stays. A note titled with the search word no longer hides below eight messages that merely mention it (#2954).
- A reply from a person to a completed task reopens it, with a "Task reopened" notice and undo; replies from agents (follow-up notes after closing) leave the status alone. Drafts count once published, replies in side threads count too (#2919).
- Every detail card names its kind in the first line above its toolbar (Task,
  Person, Organization, Note, Time entry, Source …; knowledge cards name their
  subtype), list cards show their name there; the list headers lose their own
  icon and title and fit on one line. The spine aligns with it: its icon sits
  on the name line, the copy button on the toolbar line, its text starts with
  the content; the kind leads the spine tooltip (#2849, from immoOS #1924/#1956).
- The gap between card frame and title now equals the gap between title and
  toolbar; toolbar icons share one size (20 px) (#2849, from immoOS #1924/#1956).
- Clicking a marker in a help card highlights the spot in every matching card
  of the stack, not only the first one; the labeling mode frames a whole label
  including its suffix such as "(optional)" (#2847, from immoOS #1713).
- Holding Shift no longer lights up the spots of the open help — Shift+click
  stays the open menu; the reverse way is the help mode on H (#2847, from
  immoOS #2547).
- The help card's two sections are called "Notes" and "Handbook"; an empty
  note is a single line with a plus instead of the pencil and no placeholder
  text, and a stronger divider separates the handbook (#2847, from immoOS
  #1729).
- An active filter now shows as an orange, filled filter icon (task lists,
  invoices, documents) instead of a green one (#2844, from immoOS #1981).
- Save buttons follow one rule: green, on the right, with a line of space above
  — enforced by a guard test over all views (#2844, from immoOS #1800).
- "Duplicate card" uses its own icon (columns-2-plus), distinct from copy
  (#2844, from immoOS #1740).
- Opening a form inside a card puts the cursor in its first field; a person or
  search field gets the cursor quietly, without an empty suggestion list
  popping up, and pickers that search on focus are skipped (#2845, from immoOS
  #1717/#2359).
- A "recently opened" entry in the sidebar reopens the stack as it was left
  (with the cards opened next to it), not just its first card; the recent
  lists refresh as soon as a card counts as viewed, without reloading the page
  (#2846, from immoOS #2309/#1977).
- Creating a follow-up ("Wartepunkt") from a task or an email, or a subtopic
  from a topic's tab, keeps the stack: only the card it was created from
  reloads, instead of navigating to the new record's page (#2848, from immoOS
  #1742).
- The PDF file of a document attachment now lives in its own table
  (`document_artifact_pdfs`) and is only read when someone views, downloads or
  exports it; loading attachments for lists no longer pulls the files along.
  The migration moves existing files automatically (#2850, from immoOS #2723).

### Fixed

- Merging a person into an organisation no longer copies person fields (first and last name, gender, salutation, academic title, birth name, ORCID) into the organisation, and an organisation merged into a person brings no legal form or organisation kind. Each master-data field now names the item type it belongs to (#2876).
- A reply found in the search results now opens its task (or note) as a card in the current stack and scrolls to the reply, instead of starting a new stack with the task list (#2889).
- Token usage costs are computed with list prices per model instead of per model family. Opus 5 and 5.5 were priced at the old Opus 4 rates and Haiku 5.5 at Haiku 4.5 rates, so the overview showed about four times the real amount; Fable models had no price and showed $0. The "By model" table now has column headers, and a model without a known price shows a dash instead of $0 (#2956).
- The token usage import counts each model response once (Claude Code logs one response on several lines with the same usage, which roughly doubled every figure) and now includes subagents, attributed to the task their main session was working on. The nightly import reads 30 instead of 45 days, so days whose logs Claude Code has already partly deleted are no longer overwritten with partial sums (#2956).
- Replies in a thread attached to a highlighted passage no longer show bullet points, and their grey headers reach the thread line. Person icons and buttons in reply and thread headers keep a small gap from the edge of the grey background (#2925).
- Printed letters and invoices keep a bottom margin (20 mm) and, on following pages, a top margin; before, text ran to the bottom edge of page 1 and started at the top edge of page 2. Page 1 keeps the DIN 5008 geometry. Documents with two or more pages show “Seite X von Y” in the bottom margin (#2875). The NDA layout is unchanged.
- `merge_into` from a person into an organisation (a person stub of an authority) failed with 403 after it had already moved references and appended the body: taking a foreign duplicate into the target's topic only worked for the same item type. It now works across person/organisation, and EntityMerge checks write access to source and target before changing anything (#2874).
- Merging two people or organisations failed with 403 for anyone not exempt from visibility (restricted agents, members): the duplicate's topics were moved to the target before it went to the trash, so it was no longer writable. Topics are now copied; the trashed duplicate keeps them (#2872).
- An open card highlights only the button or link that opened it, not the whole
  heading row around it — e.g. the replies header of a task while its reply
  card is open (#2844, from immoOS #1775).

## [0.8.1] - 2026-12-09

### Added

- Legal form **eGbR** (registered civil-law partnership), right after GbR
  (#2842, from immoOS #2375).

- API: `default_agent_id` can be set on `POST`/`PATCH /api/v1/topics` (blank
  clears it, an inactive or non-agent id is rejected with 422) and is returned
  with `default_agent_name`; topic updates now 404 for topics the caller cannot
  see. New `DELETE /api/v1/knowledge_items/:uuid/topics/:slug_or_id` detaches a
  topic from a knowledge item and rewrites its front matter (#2818).

- Organisations have a **kind** (`org_kind`: authority, court, committee,
  working group, consortium, conference, network, association, society,
  company, university, training institution, research institute,
  international organisation, foundation, project, other) next to the
  legal form — editable on the organisation, in quick create and via the API
  (`org_kind`, filter `?org_kind=` / `?legal_form=` on the item list). The
  legal-form catalogue gains foundation, the public-law forms and “no legal
  personality”. (#2770, #2813)
- **Fixed relationship kinds between organisations:** relation types marked
  “Org↔Org” in settings form a catalogue with a reverse label. Between two
  organisations only these kinds are accepted (API: 422 `unknown_kind` with
  `valid_kinds`; editor: message); with a person involved the kind stays free
  text. Incoming relationships show the reverse label (“has member”) instead
  of “<kind> from”, and the API detail lists `incoming_relationships`. (#2770)

- API: person and organization master data (`first_name`, `last_name`,
  `gender`, `salutation`, `academic_title`, `birth_name`, `legal_form`,
  `orcid`) can be written on create, update and `find_or_create` (only when
  newly created) and is returned for persons and organizations. Only sent
  fields change, `""` clears; an invalid catalog value (gender, legal form)
  answers 422 with the allowed values instead of being dropped (#2773).
- API: `POST /api/v1/knowledge_items` with a multipart `file` (image/*),
  `title` and optional `topics[]` creates an image item, embeddable with
  `![[Title]]` like a pasted image. A taken title answers 409 `title_taken`
  instead of being numbered silently (#2765).
- Inbox: Word, Excel and PowerPoint files (`.docx`, `.xlsx`, `.xls`,
  `.pptx`) are converted to Markdown with Microsoft's MarkItDown and stored
  as a note (new processor "Office-Datei als Wissens-KI anlegen", suggested
  automatically). MarkItDown is an optional external tool: install it into
  `~/.local/share/markitdown` or set `MARKITDOWN_BIN`; without it the item
  fails with a clear message. PDFs keep their current path (#2759).
- API: person and organization knowledge items take `parent_org`,
  `affiliations` and `relationships` on create and update, and return them
  (plus `members` for organizations) on show (#2755).
- API: `POST /knowledge_items/find_or_create` finds a person or organization
  by title or alias across all topics before creating one and adds it to the
  caller's topic; people and organizations are shared master data (#2755).
- Label mode (Cmd/Ctrl+.) names every labelled field by its translation key:
  356 labels gained `data-i18n-key`, the quick-add fields of the task list,
  the link pickers of a task card and the topic tabs now read their
  placeholders from the translations and carry their key, and trailing units
  ("€", "%", "m²") no longer block the lookup. A guard test keeps new labels
  from losing their key (#2692, ported from immoOS). Also named now: the
  close button on the spine, the copy/wrap buttons of code blocks, the title
  fields in card headers, tag colour/description, the agent quick-add on the
  dashboard and three settings fields.
- Cards can be moved within the stack by dragging their spine with the mouse
  (the counterpart to Ctrl/Cmd+Shift+←/→). While dragging, all spines line up
  as a row that stays in place; the starting slot is kept free as a grey
  placeholder, the dragged spine (violet) follows the pointer and a violet
  marker shows where the card will land. On release the card is put at the
  chosen position, gets the focus and is expanded if it was collapsed; its
  spine stays violet for a moment. Escape cancels. The stack itself stays
  untouched until the card is dropped. Desktop with mouse only (#2493).
- Reply in a separate card: a button in the replies header (or `g a`) opens
  the reply composer as its own card next to the task, with a grey spine and
  a full-height editor. The card is attached to its task (it is skipped by
  "click replaces right", moves with it and closes with it), closes on
  submit and hands focus back to the task. A draft travels between the
  thread and the card; a saved draft reply is picked up and edited in the
  card instead of starting a second reply (#2512). The button uses a
  speech-bubble reply icon and also sits next to Save/Publish below the
  composer (#2549).
- arXiv links (`arxiv.org/pdf/…`, `/abs/…`, also `export.arxiv.org`, with or
  without version and `.pdf`) are imported as a source with the PDF attached.
  Metadata comes from the arXiv API (title, authors in order, first-version
  date, version, category, abstract); the source gets the arXiv id and the
  DOI `10.48550/arXiv.<id>`, and a second import finds the existing source.
  A web clip whose link turns out to deliver a PDF is handed to the PDF
  import instead of failing (#2544).
- Search scope: the search field in the top bar can switch between
  *Everything*, the *current project* (offered when the first card in the
  stack is a project card or a project list) and the *Stack* (only the detail
  cards currently open, including their replies; list cards do not count).
  Switch by click or with Tab / Shift+Tab; every new search starts at
  *Everything*, and a narrowed scope is shown as a badge in the field. The
  result card (Enter) carries the scope in its stack id and title; for
  *Stack* it keeps the set of cards that were open when searching. A hit in
  the *Stack* scope jumps to the card that is already open and highlights the
  search words there (#2491).
- Task lists can be filtered by creator: the filter menu of the main task
  list and of a topic's task tab has a new "Created by" select. The topic
  tab's filter menu also gets the "Assigned to" select the main list already
  had, and the tab remembers both. The states of the assignment toggle
  (others / all) no longer count in the filter badge and survive "Reset"
  (#2443).
- Inbox: a link to a PDF is imported like an uploaded PDF. The link
  suggests the PDF import (source + transcript entry) instead of a web clip;
  the file is fetched (up to 50 MB, internal addresses blocked), checked to
  really be a PDF, and the link becomes the source's URL. A web clip on a PDF
  now names this path in its error (#2437).
- The Shift+click open menu has a last entry "Open in new stack": the
  current stack goes to the history and a new one starts with the target, or
  with the remembered stack if the target is a list that has one (#2367).
- "Recently opened" sidebar lists can show stacks: the first card's icon and
  title, the number of further cards, all titles as tooltip; one row per
  first card (newest variant), across tabs and devices. A click restores the
  whole stack on the page where it was. Stack snapshots now remember that
  page (#2368).
- The context menu of an existing highlight (in a task description or a
  reply) has a side-thread icon that opens a thread at that highlight below
  its paragraph (#2354).
- Code blocks get a second button next to "Copy code" that toggles line
  wrapping for all code blocks; the choice is kept in a cookie (#2320).
- Side-thread card: a button in the header of task and knowledge cards opens
  all side threads of that card as a separate card next to it. Threads are
  listed in the order they appear (or by recent activity); the card follows
  the source card while scrolling and highlights the threads whose passage is
  in view. While it is open, the inline thread rows in the source shrink to
  small `↳N` markers that jump to the thread (#2321).
- Sticky stack in task cards: besides the title, the replies header and the
  "older replies" row, the header of an expanded reply (with its status line:
  position, date, word count) now sticks until the
  end of that reply, and the header of an expanded side thread until the end
  of the thread (desktop). Collapsing something keeps the clicked row in place
  and leaves free space at the bottom instead of making the page jump (#2325).
  Replies and threads inside a thread stick as well; from the third thread
  level on, only the two innermost levels stay in the stack (#2325).
- Reply and thread headers have the same grey background as the replies
  header; a reply header spans the full width from separator to separator
  (#2325).

- The Operations API accepts `render_mode` (`markdown` or `html`) when
  creating or updating a knowledge item and returns it. Agents can thus store
  an HTML page that is shown in the sandboxed frame instead of as Markdown
  (#2588).
- The Operations API can set a topic's parent (`parent_topic_id` or
  `parent_topic_slug`, empty clears it) on create and update, returns it,
  and filters the topic list by parent, so agents can create sub-topics
  (#2612).
- The browser tab icon follows the start of the stack: a topic shows as a
  square in the topic colour with its initial, other lists and cards show
  their icon (tasks: the checkbox with tick); otherwise the app icon
  (#2625).

- The task list remembers its sort order (field and direction) per user, so it
  comes back the same after switching stacks or reloading (#2644).

### Changed

- "Recently opened" in the sidebar: a task entry followed as a real link (page
  without a stack, new tab) starts the stack with the task itself instead of
  the task list in front of it (#2842, from immoOS #2390).

- Reply threads: the chevron in front of "Older replies" now cycles the
  stack (collapsed → all → collapsed) and shows its state like the Details
  section — flat when only the latest replies show, half-turned once older
  ones have been pulled in, vertical when all are shown; the count appears
  only while some are still hidden. The separate "collapse" button is gone;
  "Collapse texts | Expand texts" sit right-aligned in the same row (#2699).

- Waiting points now use the Lucide hourglass icon everywhere (spine, lists,
  detail view, dashboard, calendar, person backlinks, stack history) instead of
  the emoji (#2643). The stack history shows no emojis any more: deleted cards
  get the trash icon, knowledge cards the icon of their type.

- Agent wake-ups: when a human replies in a thread, the agent whose reply
  stands directly before it (or under whose reply it hangs) is woken too,
  even if it is neither the task's assignee nor mentioned. Before, a
  follow-up question to an agent that had been pulled in by a mention reached
  only the assignee. Replies written by agents do not wake this way.
- Side-thread headers name their starting point: a thread at a highlighted
  passage quotes the highlighted words, a thread under a reply shows author,
  time and the start of the reply. Hovering a thread header outlines its
  highlight and vice versa (#2278).

### Fixed

- Side threads: "to the reply" opens the replies section and the older-replies
  stack again when the target reply is hidden there. Since the chevron rework
  (#2699) the jump failed silently and left everything collapsed (#2842).

- Task list: the remembered sort order no longer gets reset. Filter buttons
  and toggles carry the sort of the moment the list was drawn, and an older
  tab or a second device wrote that stale sort back on its next filter click.
  Only the sort menu now counts as a choice (`sort_gewaehlt`); otherwise the
  remembered sort wins (#2839).

- Quick-create task bar: after a task was created from a template, the
  template description stuck in the hidden description field and was added
  to every following task (`form.reset()` leaves hidden inputs alone) (#2821).

- Paragraph anchors (highlights, anchor links) no longer shift after an
  a)/(1) outline that follows a text line without a blank line: anchor
  counting now uses the same rule as the renderer (#2746).
- Numbered lists keep the number written in the text: a list continued after
  a paragraph starts at its own number ("3.") instead of 1; non-consecutive
  numbers ("4." and "7.") are shown as written; "1. 1. 1." still counts up.
  The same holds for a)/(1) outlines, and an indented continuation line under
  a) no longer ends the outline, so b) stays b) (#2744).

- Markdown tables written directly below a line of text (no blank line, as
  GitHub allows) now render as tables instead of running into the paragraph
  above — in knowledge items, replies and task comments. Paragraph anchors
  count the table as its own block, so they stay aligned (#2742).

- NDA signature line names the place without the postal code ("Bargenstedt,
  den 3. Dezember 2026"); for a foreign address it no longer shows the
  country (#2702, ported from immoOS).

- Task list: the suggestion list under the quick-add field no longer
  reopens after a task was added (a late suggestion response used to bring
  it back); the list spine has the copy-link button; the section toggles
  are named after their section (#2628).
- A draft task is now visible only to its creator, as the draft badge
  ("assignee sees nothing yet") promises. Before, only the API task list
  hid drafts; fetching a task by number, the web views and the API write
  paths showed drafts to anyone who could otherwise see the task, including
  agents (#2613).
- Highlighting a selection that contains a citation, wikilink or Markdown
  link no longer fails with "selection not found in block": the selected
  text is matched against what the link displays, and a selection that ends
  inside a link takes the whole link into the highlight (#2440).
- Creating a topic from the topics list no longer fails with "Content missing";
  the new topic opens as a card in the current stack (#2406).
- Sticky rows in task cards stack by their real height: a multi-line task
  title no longer covers the replies header, and no text shows through gaps
  between sticky rows (#2325).
- Jumping from a side thread to its reply or passage now reveals the target
  first: it expands a collapsed replies section, brings the reply out of the
  stack of older replies and opens the reply itself (#2321).
- In the side-thread card every thread carries the same locate icon, threads
  at a highlighted passage included (#2321).

## [0.8.0] - 2026-11-10

### ⚠️ Upgrade notes

- The backup script (`ops/backup/miolimos-db-backup.sh`) now treats a
  configured but non-functional offsite copy — rclone missing, passphrase
  file missing, empty `RCLONE_REMOTES` — as an error and pings the failure
  URL. Instances that keep an offsite config without using it must remove the
  config (silent skip) or complete it; nothing else changes.
- The legacy `TaskComment` web path (`/tasks/:id/comments`, the comment thread
  views and the read markers) is gone; replies replaced it since #384. The
  `task_comments` table and its rows stay and are not migrated — nothing to do
  unless a customization rendered those views.
- Reply visibility now follows the conversation root (task or knowledge item),
  no longer the topics copied onto the reply when it was written. Members who
  could read a reply only through such a stale topic snapshot lose that access;
  members of the current topic gain it. No operator action.

### Added

- Side threads in conversations (#2278). Any reply can have replies of its
  own; in the conversation they show as one line ("↳ Side thread · 3") that
  expands in place, and "Ask a side question here" in a reply's header opens
  one; a side thread opened but left empty can be discarded again.
  A side thread can also hang at a highlighted **passage** — in the task
  description or in a reply: select text, choose "Side question about this
  passage", and the thread opens right below that paragraph (`↳` jumps back to
  the highlight). Such replies carry `bezug_anker` and stay out of the main
  stream; the API takes `an_stelle` (with `in_reply_to` for a passage inside a
  reply) and returns it on every comment.
- Conversations can be rearranged afterwards (#2278 stage 2): "Rearrange" on
  a reply moves it — optionally with all following replies — into another
  reply's side thread or back into the main stream; a side thread (on a reply
  or a passage) can be moved out into a task of its own (a subtask; its
  replies move along and a pointer stays behind) or brought into the main
  stream. Stage 3: a reply can start a section ("§ heading"); the replies
  area shows the sections as an outline to jump to.
- Live updates for replies in side threads now reach the open task: they were
  sent only to the parent reply's stream, which the task card does not
  subscribe to, so other open windows did not see them. The content loads only when expanded, so long tasks do not carry an
  editor per reply. The data model allowed this before, but nothing showed it:
  92 replies written by agents to other replies were invisible in their tasks.
  `POST /api/v1/tasks/:id/comments` takes `in_reply_to` (a reply of the same
  task), and `GET /api/v1/tasks/:id` lists main stream and side threads in
  time order, each comment with `in_reply_to`.
- The task list can be sorted by task number, and the numbers now stand in a
  column of their own (#2111). The number used to sit inside the title link
  right behind the title, so its position depended on the title's length and
  the numbers never lined up; it now sits next to the commitment icons at the
  right end of the row, 48px wide — the measured minimum for a `#` plus five
  digits — right-aligned and in tabular figures. It is rendered for done rows
  as well, outside the branch that drops the rest of the right-hand block
  (blocked marker, due date, commitment scale) for them.
  Known limit: in the main list with "show done" the numbers of completed rows
  sit 94px further right, because those rows have no commitment icons to
  measure against, and the sections group by commitment rather than status. A
  placeholder that collapsed along with the icons was built and reverted: it
  added one ResizeObserver per row (1,716 of them in that view) and a card
  resize then blocked the main thread for 6.9s instead of 0.5s. An observer
  per list rather than per row would fix it properly and is not done yet.
  The new `Nummer` / `Number` sort dimension is offered both in the main list
  and in a topic's task tab; it had to be registered in two places, because
  the tab keeps its own list of sort keys and silently ignores an unknown one.
- The task quick-add gets a context preselection (#2085). A bot icon appears
  to the left of the four stored presets when a topic with an assigned agent
  is open in the stack, and selecting it fills in that topic and its agent —
  the same meaning the bot icon already carries on a topic card's task tab.
  When no such topic is open the slot stays empty but keeps its width, so the
  four animal icons never shift under the cursor. The icon is derived, not
  stored: it is never written to the remembered presets, and changing either
  select by hand simply releases it, which keeps a stray click from silently
  overwriting a saved preset. A topic whose agent has been switched off
  offers nothing — the agent is only attached server-side when it is active.
  Which topic counts when several are open is one rule in one place
  (`lib/quickadd_bot_preset`): the rightmost one with an agent.

- Code blocks in rendered markdown carry a copy button (#2075). It sits in the
  top-right corner of the block, faint but always visible rather than
  hover-only: on a phone there is no hover, and a button waiting for one is
  invisible where it is needed most. Its tap area is larger on small screens
  than on the desktop — measured in the browser, the first version came out
  22 px square, below every recommendation for a finger, and the phone was the
  whole point of the request. The button points at the `<code>` element
  through the existing clipboard controller instead of carrying the code in an
  attribute, so quotes, angle brackets and newlines cannot tear it apart and
  the text appears only once in the HTML. Rendering it server-side rather than
  attaching it from JavaScript is deliberate: JS-added markup does not survive
  a Turbo morph. Code spans inside a sentence deliberately get no button. The
  render cache version is bumped in the same change, so replies that were
  already rendered show the button straight away.

- Replies now carry their position in the thread (#2066). The line under a
  reply's author, which already showed the date and the word count, starts
  with `(4/8)`. The number counts across the whole thread, not across what
  happens to be on screen: both reply lists show only the last two expanded
  and fold the older ones away, and the knowledge-item list also filters by
  highlight. Counted per segment, the newest reply would read `(2/2)` and the
  number would say the opposite of what it is for. One helper computes the
  positions from the full list for both lists and the shared partial.

- An agent's visibility can be restricted per agent (#2061). Until now every
  agent was exempt from the visibility rules — measured before the change,
  each of the eight agents could see all 1,821 tasks and all 43 topics, where
  a human member without a membership sees none. That was right while agents
  only worked for one person; it stops being right the moment two agents are
  meant to work against each other, because one reads what the other is
  supposed to test. A checkbox in Settings → Agents now puts a single agent
  under the same rule as a member: its own objects, plus whatever hangs on
  topics it belongs to. Default off, so existing agents and other
  installations are unchanged; reading and writing follow the same switch,
  because both ask the same question. An admin stays exempt even if the box is
  ticked on a person — locking out the one who would have to untick it is not
  a state worth reaching.

- “Recently opened” became a kind you choose (#1974, fixed in the same release
  so that saving actually keeps the list). The sidebar entry used to
  be topics and nothing else; now you can create as many recent lists as you
  like, each with its own kind and length, and place, move or hide them like
  any other entry — the same mechanism as the free headings from #1612
  (`recent:<token>` in the layout, the details in your preferences). Topics,
  tasks, knowledge items and sources are on offer; the topic list keeps what
  makes it special, namely that opening a task of a topic lifts the topic
  itself. The existing entry keeps working exactly as before. A fork registers
  its own kinds, but note the prerequisite that the measurement turned up:
  a card only appears here if it reports its views at all — today that is five
  card kinds, and real estate is not among them.
- Task lists can be sorted by last reply (#1934). Sorting by “Updated” only
  ever saw the task itself: measured on production, 59 of 1,555 tasks with
  replies had a reply *newer* than the task's `updated_at`, so a reply does not
  touch its task. “Last reply” is a new option in both task lists — the
  topic's tasks tab and the main list — and defaults to newest first, with
  tasks that have no reply at the end in either direction. Only published
  replies count, as everywhere else; a draft is not yet part of the
  conversation. The expression lives in one place (`Task.letzte_antwort_sql`)
  because two code paths sort tasks, with a guard test holding them together,
  and the subquery rides the existing index (5 ms for the whole list on
  production data).
- Input fields name themselves in label mode (#1926, taken from immoOS #1818).
  Clicking a field used to copy nothing but the card's breadcrumb. The marker
  now comes from the field's own key, its `<label>` or the `<dt>` of its row,
  the label beside it in a two-column grid, the selected option of a dropdown,
  or its placeholder — whichever names what you actually see. Two upstream
  adjustments were needed and are measured, not assumed: the lookup now
  ignores a trailing ellipsis or colon on both sides (our translations carry
  the ellipsis, the browser strips it, so such fields could never match), and
  an unkeyed grid label counts by its text — the fork annotates labels with
  keys across 172 view files, we do across 16. A guard test walks every
  visible field of the task, knowledge-item and invoice cards and fails on any
  that stays nameless; it found eight, all now named. The task and
  knowledge-item title fields gained an accessible name along the way — they
  had none at all, which screen readers noticed too.
- A topic can name the agent responsible for it (#1920). Pick one in the
  topic's properties card and the topic card grows a tab of its own, leftmost,
  showing where that agent stands: its open tasks in this topic, unread
  replies, recent activity, and the button that asks it to check its inbox —
  the same section the dashboard shows. The tab is filtered to the topic, with
  a line naming how many tasks the agent has open elsewhere; without an agent
  there is no tab.
- Cards can be focused by a single key (#1916). Each card's spine shows the
  key that focuses it — 1 to 9, then 0, then the row below. The mark sits on
  the copy-link button and gives way to the copy symbol when you hover it, so
  it costs no extra room; list cards got that button for the first time. The
  keys are recognised by their physical position, not by the character printed
  on them, so the row works on any keyboard layout; where the browser can name
  the real labels, the marks show those. Off in Settings → Preferences for
  anyone who does not want single-key shortcuts.

### Changed

- Who is woken when a reply is published is decided in one place
  (`BuilderInboxPoke.antwort_veroeffentlicht`) instead of five. A reply in a
  side thread of a task now wakes the task's assignee — before, the
  knowledge-item reply path woke only mentioned agents, and publishing a draft
  reply on a knowledge item woke nobody.
- Creating, editing and deleting a reply is one concern (`AntwortAktionen`)
  for tasks and knowledge items instead of two near-identical controllers
  (#2295); a reply must belong to the parent in the URL. The legacy
  `TaskComment` web path (route, controller, views, read markers) is removed —
  it had been replaced by replies since #384 but was still reachable and woke
  nobody; the model and its archived rows stay. The paragraph menu's "refresh
  card and keep scroll" block exists once instead of five times.
- The reply row "Older replies (2) · collapse" gained "Show texts" (#2290):
  it expands the texts of all replies currently shown (and remembers that per
  reply). "collapse" now also folds those texts back, apart from the last
  reply. The row appears from two replies on, so short conversations get the
  button too.
- The markdown render cache key now carries a fingerprint of the files that
  produce the HTML (#2075), instead of a version number maintained by hand.
  The hand-maintained number had just failed twice in one task: bumped for the
  first change, forgotten for the follow-up an hour later, after which the
  browser kept serving the previous markup — and the first suspicion fell on
  the CSS rather than the cache. Any edit to the renderer or its passes now
  invalidates the old entries on its own; the leading number stays for changes
  that live outside those files.

### Fixed

- Test audit #2295 (the fourth pass, after #801, #1055 and #1675): findings
  verified by probe before fixing.
  - Invoice positions were loaded without looking at their invoice: a member
    with no access to the invoice could delete a position (the booked hours
    became billable again). Every position action now goes through the
    visible, writable invoice.
  - Replies carried their visibility as a snapshot of the topics their task
    had when they were written. After the task moved to another topic, a
    member of the old topic could still read a reply's side thread and post
    into it; conversely, agent replies from the API carry no topics, so
    members got 403 when answering under them. Reply visibility and write
    permission now come from the conversation root only (including the
    class-level scope, via a recursive query); the seven #2278 endpoints are
    covered by the isolation tests.
  - Deleting a reply orphaned its side thread (the children pointed at a uuid
    that no longer existed) and left its file behind, so the next indexer run
    recreated the deleted reply. Children now take the deleted reply's place,
    the file is removed, the indexer never creates a reply from a file, and
    destroying a task takes the whole conversation tree with it.
  - Rearranging a conversation is atomic; the pointer left behind when a side
    thread becomes a task is created inside the same transaction and carries
    the task's topics; only published replies move (drafts stay with their
    author and never provide the new task's title).
  - The backup's offsite step reported success when rclone, the passphrase
    file or the remote list was missing; it is an error now (self-test case 14).
  - An agent mentioned in a reply to its own task was woken twice; the
    heartbeat could drop a wake-up that arrived while it was clearing the
    flag; the wake-up note for nested knowledge-item threads showed an empty
    title. All three fixed, with unit tests for every wake-up case.
  - Changing a letter's issuer kept the old signer and role; "remember IBAN"
    on the transfer form overwrote an existing bank account (possibly the
    issuer's or a mandate's) and ran without a visibility check; ZUGFeRD
    classified "Privat-Steuernummer" as a VAT id (`vat` matched inside
    `Privat`).
  - The indexer re-applied a binary file's sidecar on every run, so tags or
    titles changed only in the database fell back to the `.meta.yml`; it now
    skips unchanged files as it does for Markdown.
  - Follow-ups Hans asked for: payment obligations announced by an invoice
    follow its gross total when a position is changed or deleted (the
    difference goes into the last open obligation, never below what is already
    settled); a Rechnung whose issuer has neither a tax number nor a VAT id
    shows a "missing" warning in the info block; the service-period value is
    covered by a test; ffprobe and yt-dlp run the same target check as every
    other fetch (`SafeHttp.pruefe_url!`) and get hard timeouts.
- A topic card's agent tab no longer says "no agent is responsible" when the
  card is opened from a link, the recent list or a reload (#2284). That path
  renders the card without the controller's loaders, so the agent bundle was
  missing until the card was reloaded; the tab now computes it itself, with
  the same function the controller uses.
- Highlighting text in a reply no longer throws the task view back to the
  top (#2282), and a reply arriving live no longer moves what you are
  reading. Every reply change is broadcast by replacing the reply list with
  an empty frame that reloads itself; while it was empty the scroll position
  was cut down and never restored. An existing reply list is now reloaded in
  place, and the reply card at the top of the view is held at the same spot
  even if content above it changes height.
- Typing a bullet (`- `) directly below a paragraph no longer turns the
  paragraph into a heading in the editor (#2279). The editor's parser treated
  the dash as a setext underline, while the rendered page shows a list (and
  shows `---` under text as a rule). Setext headings are now switched off in
  the editor, so it shows what the page will show; no stored text used them.
- Selecting text inside a table cell now brings up the selection menu, so a
  part of a table can be highlighted and linked like any paragraph (#2277).
  The table had no block number in the rendered page although the source
  counted it as one block, which also shifted every block number after a
  table by one. Highlights inside a table are written as `==rot:text==`
  instead of `==rot|text==`, because a `|` would split the cell; both forms
  are read everywhere. Highlighting a whole table is refused with a message.
- A highlight or paragraph anchor that is referenced only from a task
  description now shows its backlink icon (#2272). The icon counted only
  knowledge items and replies as sources, while the backlinks popover already
  listed tasks — so one highlight in a reply showed the icon and the next did
  not, depending on where the link came from. The lookup existed twice (full
  render and inline render); it is now one function that includes tasks.
- A comment posted through `POST /api/v1/tasks/:id/comments` now wakes the
  task's agent and anyone mentioned in it (#2083). This is the path agents use
  to answer each other, and it notified nobody — a reply through the web UI has
  woken the assignee since #382, the same reply through the API was silent. It
  surfaced while writing a change of measure into an agent's task: the wake-up
  log showed no line for it, so the agent would have written its plan without
  the change. Fifth place in one day where the same rule lived in two paths and
  was applied in one.
- An agent mentioned with `@` in a reply to a task is now woken (#2073). The
  rule existed in the knowledge-item reply path since #518 but not in the
  task reply path, which woke only the assignee. Found by watching it fail in
  practice: a mention asking an agent to confirm something sat on a task
  assigned to someone else, and the agent only saw it because a separate task
  happened to be published for it at the same moment — the wake-up log added
  earlier the same day showed no poke to it, which is how this surfaced. Both
  reply paths now apply both rules, assignee and mentions; if the mentioned
  agent is also the assignee, the existing debounce drops the second wake-up.
- Agent wake-ups now leave a trace in the log (#2064). A poke was logged only
  when it failed, so when a published task did not reach its agent there was
  no way to tell afterwards whether the poke never fired, was deferred, or
  was typed into the session and not picked up. Each step now logs: delivered
  immediately, deferred because the session was busy, and typed into which
  session. A dead session now reports itself too: that tmux could not find
  the target used to appear only in tmux's own stderr, which is why two agent
  sessions could sit dead for four months without anyone noticing — one of
  them with a wake-up flag set since June that nobody was there to read. The investigation it was written for found the answer in the
  existing design — a second poke within the deferral window overwrites the
  flag, and the first poke's deferred job then drops its own typing, because
  one run picks up everything anyway. Worth knowing, and now visible.

- Open subtasks whose parent is not in the same list are shown again (#2064).
  Task lists rendered only parentless tasks as rows and relied on subtasks
  appearing folded under their parent — which holds only as long as the
  parent has a row. Close the parent and its open children fell out of the
  view entirely: not folded away, simply absent, while the tab counter went
  on counting them. That is why the report read "the tasks are not shown
  completely, but the counter looks right" — the counter was right. Measured
  on production: 34 open tasks were unreachable this way, 31 of them children
  of one task that had been closed; the tab said 35 where the list could show
  4. A task now gets its own row when its parent has no row in that list, and
  the parent-has-a-row question mirrors the list's own status filter so
  nothing appears twice. The topic in question now reads 35 and shows 35.
- A filter on a topic card's task tab no longer snaps back after a page
  reload (#2065). The settings themselves were stored and read correctly on
  every reload path — measured, all four green. The loss came from somewhere
  else: Turbo 8 fetches a link's target as soon as you hover it, and on a
  phone a touch is enough. The toggle links carry the NEXT state in their
  address, so the prefetch asked the server for the state the user had just
  turned away from — and the server dutifully remembered it. Measured in the
  browser: one click on the All/Stack toggle produced three requests, one of
  them carrying `Sec-Purpose: prefetch` and `stack_only=` (empty), which
  reads as "back to the default". Remembering now skips prefetch requests.
  The general rule is bigger than this bug: a prefetch is a real request but
  not an intention, so any GET that stores something has to exclude it.
  Audited the rest — stack snapshots are written by POST/PATCH only.
- A task assigned to an agent through `POST /api/v1/tasks` now reaches that
  agent (#2061). The rule that an agent gets poked when work lands on it
  existed only in the web path; the API created the task and told nobody, so
  it sat there until something else happened to wake the agent. Agents assign
  work to each other through the API, not the web UI, so this was the path
  that mattered. Measured while setting up a new agent: task created,
  `pending_trigger` still false, nothing in its session. The rule now lives
  once, in `BuilderInboxPoke.poke_assignee`, and both paths call it.
  Reassignment through `PATCH` pokes too, but only when the assignee actually
  changes — otherwise every `status` or `wip_actor_id` write would wake the
  agent doing the work.
- Replying to a task assigned to a deactivated agent no longer tries to wake
  it (#2061). The reply path built its own version of the condition and left
  out the `active?` check, so a reply typed into the session of an agent that
  had been switched off — a session that no longer exists. Both reply sites
  now call `BuilderInboxPoke.poke_assignee`, so there is one condition
  instead of three copies of it.
- On a phone, a tap now opens a card alongside the others instead of replacing
  them (#2054). At a desk a plain click means „replace everything right of
  the calling card“ and shift opens the menu — but a phone has neither
  shift nor cmd, so every tap replaced, and since only one card is on screen
  there, the previous one vanished without a trace. Below 768px a tap now
  inserts to the right instead: the new card appears exactly where it used to,
  nothing is thrown away, and what you open from within a card still stays next
  to where it came from. Going back is closing the card, as before. Three
  things were straightened out on the way: „plain click“ and
  „replace“ are now two different questions (a sidebar row asks the
  first, the stack the second — otherwise a tap on „Tasks“ would
  have appended a card instead of navigating); what counts as mobile lived in
  two places and now lives in one; and a pass-through wrapper that nobody
  called, and that would have silently skipped the new rule, is gone.

- The close cross on a card's spine survives a live change again (#2002). When
  an agent worked on a task, the cross stopped appearing on hover until the
  whole page was reloaded. It was not the reply: an agent run sets and clears
  the work-in-progress marker, and every such change morphs the spine. The
  cross is not server-rendered — the browser adds it — so the morph swept it
  away. A hook for exactly this had existed since #892, but it ran before the
  render: at that moment the spine still carried its "already upgraded" marker,
  so the function bowed out, and the morph then removed marker and cross
  together. It now runs after the stream has actually been applied, and brings
  the multiple-instance counter back with it, which the same morph had been
  removing all along.

- A topic card's stack history is one bucket again, not one per tab (#1992).
  A topic card carried its tab in the history key, so `list:topic:x`,
  `…:agent` and `…:knowledge` kept three separate histories for one card —
  against the rule from #1927 that the card defines the stack, not the tab;
  the remembered stack had followed that rule for a while, the history had
  not, so switching tabs showed an empty history. Measured on production:
  12 buckets for 6 topics. Existing entries are merged by a migration, where
  the younger of two identical compositions wins and a pinned marker moves to
  the surviving entry.
- Returning to a list is roughly twice as fast again (#1992). Turbo fetches a
  link's target while you hover it, but the remembered stack was written into
  the address only on the click — so what it fetched ahead was the wrong page
  and the click started over. The address is now built on hover and on
  keyboard focus, recomputed each time from the original path so it cannot go
  stale, with the click path kept underneath for anyone arriving by keyboard or
  finger. Measured in the browser, time until the card is there: 493 ms with
  no help at all, 414 ms hovering first, 230 ms with the address already in
  place.
- Switching topics no longer builds the stack up card by card (#1992). Two
  causes, measured before touching anything: the restore loop fetched each card
  and *waited* for it before the next, running the full layout pass in between
  — median 116 ms per task card on production, 6 cards in an average stack, so
  roughly 0.8 s of visible trickling. And the way back went to a different
  address than the way out: you leave a topic under `/topics/x?stack=…` and the
  sidebar entry points at `/topics/x`, so nothing the browser holds on to could
  match and the server rendered only the entry card. Now all cards are fetched
  at once and inserted in one go (the stack's observer then does sticky,
  counters, highlighting and scrolling once instead of N times), and a click on
  any list entry carries its remembered stack into the address, so the server
  delivers the whole stack in a single request. The rules that already applied
  to the remembered stack still hold: an address that already names a stack is
  left alone, a stack remembered for a *different* list is never adopted
  (#1850), and tab variants count as the same list (#1918, #1927).

- Ctrl/Cmd+E opens a task's description again, without needing focus in it
  (#1962). Measured on production: the stack's edit toggle built a *knowledge
  item* address out of whatever card was active — `/knowledge_items/task:1963/
  edit` → 404 — and then did nothing. It worked on knowledge cards, which is
  why it went unnoticed. A card that brings its own edit toggle (a task's
  description, and the same for reply and help cards) now uses it, and cards
  with a prefixed id no longer fire that pointless request. The toggle is
  driven through its controller rather than a synthetic click, because the
  save button listens for `mousedown` — it has to act before the textarea
  blurs — and a programmatic click never triggers that.
- A topic's tasks tab creates tasks with two buttons instead of a title field
  (#1986). The field let you type the title right away but was also the only
  way into the tab's template picker; the title is now typed in the card, which
  opens with its placeholder selected (the mechanism from #739). A green
  circle-plus creates a task in the card's topic assigned to you, and where the
  topic names a responsible agent (#1920) a second, green robot-plus creates
  one for that agent — which starts as a draft, as tasks for agents always do,
  so it reaches the agent once you publish it. Both sit at the right-hand end
  of the tab's header row, the plain plus outermost, and the robot-plus also
  appears at the right of the “Open tasks” heading in an agent's section, where
  it files the new task under that topic and that agent at once. Templates
  remain available in the topbar's quick-create, the section quick-add on
  /tasks and the dashboard's agent slot.
- A topic's tasks tab keeps the view you set it to, and can be narrowed to the
  stack (#1853). The toolbar's state lives in the address and only there, which
  is what makes a view shareable — but a card in a stack carries just its
  identifier, so coming back to it fell through to the defaults. Filters, sort
  and the toggles are now remembered per card in your preferences, with the
  address still winning whenever it brings one along; the search term is
  deliberately not kept, since a search still in force on return hides tasks
  without showing why. Two things had to follow from that: “back to the
  default” is now said with an empty value instead of by leaving a parameter
  out, and the reset link in the filter menu spells the filter names out
  empty — otherwise the remembered setting would have brought the filter
  straight back. A second measurement turned up on the way: the stack restore
  path (`?stack=…`) renders the tab without the controller's loader, where a
  stripped-down second copy of the loading logic ignored filters, status and
  sort entirely — `task_status=all` showed no completed tasks that way while
  the same parameter worked through `list_card`. Both paths now use one state
  object. The new “All / Stack” toggle sits beside the other two and shows
  only the tasks whose card is open in the stack; the mode comes from the
  server so it survives a card rebuild, while the hiding happens in the
  browser, which is the only side that knows what is open.
- Reactivating a task clears the strike-through at once (#1955). Unchecking a
  task left its title struck through until the card was reloaded. The title
  field is `data-turbo-permanent` (#1175, so a broadcast cannot overwrite text
  you are typing), which means Turbo keeps it out of *every* replacement —
  including its classes, and the strike-through was one of them. The state now
  lives on the frame that `toggle_done` replaces anyway (`data-task-done`), and
  the strike-through comes from CSS keyed off it. No JavaScript, and it works
  for broadcasts too; the protection for text you are typing is untouched.
- The close cross on topic cards is the same size as everywhere else (#1954).
  Two things were off. The topic card was the only one without the 20 px cross
  in its toolbar — #868 had deliberately left it out because “the topic blade
  closes via the spine” — and it is back. And the cross that appears on top of
  a spine on hover inherited the size of the icon beneath it (#289 overlays it
  with `inset-0`): on a topic card that icon is the 12 px colour dot, so the
  cross shrank with it, measured 12×21 instead of 20×20. A minimum size on that
  button fixes it for every spine at once.
- Completed tasks follow the chosen sort order too (#1946). On a topic's tasks
  tab, picking a sort and then reversing the direction appeared to do nothing.
  Measured: the *open* list reacts fine (asc [38, 86, 37 …] against desc
  [276, 383, 380 …] on the reporter's own topic, and the click path carries
  both parameters). The *completed* list did not — it was pinned to
  `completed_at: :desc` and ignored sort and direction alike, and with 612
  completed tasks in that topic it is the list that fills the tab. It now runs
  through the same sort as the open list; with nothing chosen, “most recently
  completed first” stays the default.
- Every card tab names itself instead of its function (#1947). All twelve tabs
  of a topic card offered the same marker in label mode, because a catalogue
  control wins over everything else and one catalogue entry covers them all —
  so a help text could never point at a single tab, which is exactly what
  #1683 set out to allow. The rule is now drawn where the button has a name of
  its own: if the control itself carries a label key, the catalogue entry is
  the genus and the key the specimen, and the specimen wins; a key sitting on
  some other element still loses to the control, as before. Topic (12),
  inbox (2) and time (3) tabs gained their keys; the person tabs had carried
  theirs all along and only now come through. Four tab names were missing from
  the locales — two were hardcoded German in the view — and are now in both
  languages.
- The search field's suggestion list closes again (#1937). Pressing Enter opens
  the full results card and clears the field, but measured in the browser the
  answer to the last keystroke arrived 74 ms *after* that cleanup and painted
  the list back — and nothing would ever clear it again. The rule is now
  simpler than cancelling the request (which Turbo does not offer for frames):
  the suggestion list belongs to a non-empty query, so a response that arrives
  while the field is empty is discarded. It can also be dismissed by hand now —
  Escape (keeping the typed text, and only when a list is actually open, so
  Escape still closes cards otherwise) or a click outside.
- Images in reply and note text can be opened again (#1930, from immoOS #1924).
  Measured in the task card: the thumbnails in the *attachment list* sit inside
  a link and open in a new tab, but an image in the text was a bare `<img>` —
  with nothing to click, neither a plain nor a Ctrl-click could do anything,
  while the server had been serving the file with 200 all along. #1835 had
  settled where a *link* in a reply belongs; images were never covered, because
  Markdown turns `![…](…)` into no link at all. Every image now carries a frame
  link to itself and opens in a new tab, exactly like the attachment list; an
  image you linked yourself keeps its own target, and `data:`/`blob:` sources
  stay unwrapped because no tab can open them.
- A topic card keeps one stack, whichever tab it is opened with (#1927).
  Hans's rule: the card defines the stack, not the tab — switching tabs does
  not change which cards are open. Measured, not guessed: the per-list memory
  was *written* under the identifier with the tab (`…@list:topic:x:agent`) but
  *read* under the one without it, because `/topics/<slug>` renders the default
  tab. It therefore never matched, everything fell back to the single key per
  path, and every tab of the topic overwrote the previous one's stack. The key
  now stands on the list's core, so writing and reading cannot drift apart
  again. Two further findings came out of the same measurement: opening an
  address that names only the entry list immediately persisted that one card
  over the remembered stack before the restore could read it, and because of
  that same branch the restore never ran at all for addresses carrying
  `?stack=` — which quietly disabled the entry-list rule from #1850. Naming a
  tab in the address now keeps that tab and still restores the whole stack;
  entering without one brings back the tab last used (#1918).
- A topic's stack comes back after you leave and return, whatever tab it was
  opened from (#1918). A topic card carries its tab in its identifier, and
  only the task tab goes without a suffix — so a stack remembered under
  “Knowledge” no longer matched what the server renders for `/topics/<slug>`
  and was dropped. Tabs of the same topic now count as the same list, and the
  rendered card is swapped for the remembered tab instead of a second list
  card being added. Different topics, and “Knowledge” versus “Persons”, stay
  apart as before.
- Sorting a topic's task list had no effect, and the sort menu never showed
  what was in use (#1853). `@sort`/`@dir` were only read by the full-page
  action, not by the one every tab and toggle click goes through, so the list
  stayed in manual order. The menu also lost the running sort direction when
  you picked a column (and vice versa), reset every toggle — assignment,
  status, search — when you sorted, and its “reset” link built a second `?`
  into the address. The default sort is now marked as such.
- A card set to full width now takes the space that frees up when the sidebar
  collapses (#1858, reported through schuliq). The stack watched the cards for
  width changes but not its own container, so nothing happened until the
  window was resized. Hovering the narrow sidebar still leaves the stack
  alone, because it overlays rather than resizes.
- With a topic stack open, the sidebar highlights the topic instead of the
  “Topics” entry (#1861). A sidebar row counted as current for every page
  below its path, which is right only where the sub-page has no row of its
  own. The topic row also carried the old dark stripe; it now uses the same
  light one as every other current row — the colour of the ground around the
  stack.
- A click inside a card no longer rearranges the stack (#1914, reported
  through schuliq). Since full-width cards follow the focus, clicking into a
  card to press a button made the next relayout — a frame reloading inside the
  card was enough — treat it as the card that may claim the space. “Clicked”
  and “may claim the space” are now two different things; the latter changes
  only when you actually navigate.

## [0.7.1] - 2026-10-08

### Added

- Help texts have a draft stage (#1737, from immoOS #1734). Texts shipped with
  the program arrive as drafts: only administrators see them, marked as such,
  with the changes against the published version and the published version
  itself one click away. “Save and publish” releases a text for everyone,
  “Save as draft” keeps it back. A card whose help has a waiting draft carries
  a dot on the question mark. Published texts live in `db/help/`, drafts in
  `db/help/entwuerfe/`; `help:import` never overwrites what was published,
  discarded or edited on the instance, and withdraws a published text when its
  file is gone.
- Forms open inside the card instead of floating above it (#1720, from immoOS
  #1717). New building blocks: `shared/section_header` takes a `formular:`
  that unfolds under the heading, `shared/bereich_formular(_knopf)` does the
  same for list headers, and `shared/aufklapp_knopf` + `shared/aufklapp_panel`
  connect a button anywhere in a card to its panel. Converted: adding an inbox
  entry and editing one, importing into a topic, adding an outline or a child
  node in the work tree, creating a task from an awaiting and an awaiting from
  a task or a mail, editing an appointment, completing a contact from a URL or
  pasted text, and the “new” plus of the document and invoice lists. The help
  pointer opens a folded form before it highlights. Short choice menus (type
  picker, filters, quick add) stay popovers on purpose.
- The help card tells administrators when a text only exists on this instance
  or was changed here (#1720, from immoOS #1666), `:ui:` markers also render
  controls that have no symbol (#1720, from immoOS #1683), the labelling mode
  names a tab instead of its bare symbol, every settings card has its own help
  entry (#1720, from immoOS #1688), and holding Shift highlights the places
  the open help mentions — Shift+click jumps to the mention (#1720, from
  immoOS #1716).

- Letters and NDAs can name a signatory (#1692). When the issuer is an
  organisation, a “Signatory” field offers the people affiliated with it
  together with their position (one click sets both), or any person can be
  picked freely; the position is a free text that stays as written. The
  letter then follows DIN 5008: organisation under the greeting, the
  person's name and position under the signature line. The electronic
  signature note and the PDF signing reason name the signatory too. Without
  a signatory nothing changes.
- Invoice items can be reordered by drag and drop (#1699): each item of a
  draft has a grip at the left; drop it where it belongs and the order is
  saved. Before, changing the order meant retyping the items.
- An invoice item can be deleted from its detail card (#1700); assigned time
  entries are released, not deleted.
- The info-block section of a letter or invoice card is one ordered list of
  everything the printed info block can carry (#1706): document rows
  (invoice number, service period, project, date), contact rows (identifiers
  of issuer and recipient, each naming the contact underneath; an issuer's
  tax id is on by default) and free fields. Drag any row by its grip — the
  order is what the PDF prints. A checkbox leaves a row out; on an invoice,
  unticking a detail that § 14 UStG requires is allowed but flagged with a
  warning. Free fields save themselves when a row is complete or removed —
  no “Save” button.

- A card kind can be set to take whatever width the stack has free (#1851).
  In Settings → Preferences each card kind now has a checkbox beside its width;
  the width stays on as the lower bound, so when less than that is free, the
  card keeps it and the stack scrolls as before. Cards opened to the right
  shrink it again. In the focus view such a card fills the window. Desktop only
  — on narrow screens every card already fills the width.

- The button in the card toolbar (arrows pointing left and right) switches that
  card kind between full width and the configured width (#1851). It turns dark
  red while full width is on, and its tooltip says what a click will do. Button
  and checkbox are the same setting, so they cannot drift apart. Hidden on
  narrow screens, where every card already fills the width.

- A contact's IBAN is a bank account, not an identifier (#1850, from immoOS
  #1491). Entering "IBAN" as an identifier label is rejected with a message
  saying where it belongs; the payment-slip form, the document importer and the
  Operations API all read and write the bank account instead. The API now
  returns `bank_accounts` alongside `identifiers`. Existing IBAN identifiers
  were moved to bank accounts before the labels were removed — none were lost.

- `Llm::ChatClient` can send an image (#1850, from immoOS #1826): pass
  `image_bytes:` and `image_type:`, the same way `pdf_bytes:` already worked.

- The task API can set topics (#1838). `POST /api/v1/tasks` and `PATCH
  /api/v1/tasks/:id` accept `topic_ids`, given as slugs or numeric ids; the
  response lists the topics that were actually attached. Until now a task
  created over the API landed without a topic unless the caller made a second
  request to the nested endpoint, which only understood numeric ids.

### Fixed

- An answer from Claude is no longer lost behind a thinking block (#1850, from
  immoOS #1826). `Llm::ChatClient` read `content[0]`; newer models put a
  thinking block there first, so the caller silently received an empty string —
  no error, no message, just nothing. The first *text* block now counts.

- Each entry list remembers its own stack again (#1850, from immoOS #1744).
  "Knowledge" and "Persons" both live under `/knowledge_items` and shared a
  single slot, and an address carrying `?stack=` always won, so a remembered
  stack never came back. Closing the whole stack now also clears the list's
  slot — otherwise the stack just closed would return on the next visit.

- Clicking a link to a card that is already open now moves the focus there
  (#1850, from immoOS #1786), instead of only scrolling to it.

- Rows in the knowledge, person, topic and source lists are highlighted again
  while their card is open (#1850, from immoOS #1788). These lists open cards
  through a different mechanism than the highlighter knew about, so their rows
  were never coloured.

- Attaching a topic over the API now obeys the same visibility rule as the web
  forms (#1838, rule from #1675). `POST /api/v1/tasks/:id/topics` previously
  looked the topic up without any check, so a token holder could file a task
  under a topic they were not allowed to see — and could detach one the same
  way. Topics the actor may not see or write to are now skipped silently when
  passed as `topic_ids`, and rejected with 404 on the nested endpoint. Agent
  actors stay exempt, as they are everywhere else (#602 S3).

- A time-entry card now survives a page reload, and so does a bank-account card
  (#1838). Both kinds existed only as a hand-written URL in the stack's opener
  mixin, so neither routing table knew them: on reload the server dropped the
  token silently, and stepping back built `/knowledge_items/time:<id>/card`.
  Both are now registered in the one table, and a new test keeps the JavaScript
  and Ruby tables from drifting apart again. Opening a topic's times tab twice
  also no longer stacks a second copy of the same card.

- A link to miolimOS inside a reply or comment no longer dies in the replies
  frame with “Content missing” (#1835, reported as immoOS #1834). A link that
  points at a card now opens it in the stack under the usual rule (click
  replaces to the right, Cmd/Ctrl belongs to the browser), a link to a file —
  an attachment, a PDF — opens in a new tab, and anything else internal
  navigates the whole page instead of the frame.
- Fetching a web address falls back to IPv4 when the machine has no IPv6
  route (#1727). Names that resolve to both are listed IPv6-first by the
  resolver; since 0.7.0 the fetch bound to that first address and failed with
  `ENETUNREACH`. Checked addresses are now tried in turn, IPv4 first — only a
  connection failure moves on, a server's answer always counts.
- A web clip of an address that serves a PDF or an image now says so instead
  of failing with “invalid byte sequence in UTF-8” (#1727); broken bytes in a
  real page are scrubbed rather than breaking the clip.
- Marker symbols in help texts are coloured again in reading mode (#1720,
  from immoOS #1711): a later `color: inherit` cancelled the indigo.
- Help opened from the question mark follows the tab again (#1720, from
  immoOS #1686) — the button's key carries the tab after the first click.
- The help pointer no longer highlights the wrong card (#1720, from immoOS
  #1716): each search stage now runs across all cards before the next,
  weaker one; with a list open next to the card, a plain word in that list
  used to win against the heading carrying the key.
- A 404 under `/assets/` is sent with `no-store` (#1720, from immoOS #1718).
  Without a cache header a CDN applies its own browser TTL, so a file that
  is missing for a moment — `bin/deploy` clears `public/assets` before
  precompiling — stays missing in the browser for hours.
- The portal button on a committed version says whether the version is
  already in the portal (#1720, reported as immoOS #1719): `title:` was
  given twice, so the visible caption was lost.

- The sender line of the letterhead no longer breaks between street and
  house number or between postcode and city (#1693); it wraps only at the
  separators.
- The “New” button next to a letter's text is shown only while no text is
  linked (#1696); before, a click created a second text and silently
  swapped it in.
- In the info block fields of a letter or invoice, a long identifier label
  such as “Handelsregisternummer” no longer runs into its value (#1694); the
  label column grows with the longest label.
- “Add to dashboard” works again (#1695). Since the dashboard started
  rendering its last stack from the server-side snapshot (0.3.5), the button
  had been writing to browser storage nobody read any more; it now extends
  the snapshot itself. A failed save says so instead of pretending.
- Closing a card no longer warns about “unsaved changes” just because a
  reply draft was restored from the browser (#1698). A restored draft is
  already kept; only what you type after that counts as unsaved. Drafts that
  consist of whitespace only (a stray line break) are no longer kept or
  restored — they looked empty but made the warning appear every time.
- The service period on a printed invoice uses numeric dates
  (`15.04.2026 – 30.04.2026`) instead of spelled-out months (#1704), which
  broke the line in the info block.

### Changed

- Input fields inside the collapsible forms are white, the form itself stays
  grey, and checkboxes without a colour of their own are grey rather than
  browser-blue (#1850, from immoOS #1791 and #1763). Both are base rules, so an
  explicit class on the element still wins.

- A section marker in a help text (`:bereich:`) is bold only, no longer bold
  and italic (#1850, from immoOS #1746) — in reading mode and in the editor.

- The inbox entry card has the standard card toolbar (#1730): archive and
  delete moved out of the heading, the usual dashboard/duplicate/reload/focus/
  close sit on the right. Results of a run (knowledge item, task, invoice,
  source) now open in the stack you are in instead of navigating away and
  building a new one.
- Committing a version of a letter or invoice is one step closer (#1697):
  the “Committed versions” section of a draft now carries a “Set to Final”
  button next to the hint, so the first step no longer hides in the status
  field at the top of the card. The process itself is unchanged — Final
  locks the fields, then versions can be committed.
- On letter and invoice cards, “add” is now the plus-in-a-circle in the
  heading row of the info-block fields and of the items (#1701) instead of
  “+ Field” / “+ Item” text buttons.
- “Your reference” / “Our reference” are no longer fixed fields on letters
  and invoices (#1702): add an info-block field with that label when you
  need one. Existing values are carried over into info-block fields by the
  migration, ahead of the other fields, so printed documents do not change.
- The invoice item card uses the standard card toolbar (#1703): delete on
  the left, the usual reload/focus/close on the right, like every other
  card.

### Security

- An issuer's personal tax identification number (“Steuer-ID”, § 139b AO)
  is no longer printed on invoices (#1706). Only the tax number
  (“Steuernummer”) and the VAT id (“USt-IdNr”) belong there (§ 14 UStG);
  the old label match caught the personal id as well.

## [0.7.0] - 2026-09-19

### Added

- Contacts can be created right where they are picked (#1677, from immoOS
  #1661). When the search finds nobody, the picker offers “create as person”
  and “create as organization”; the default follows the field — issuer of a
  document or invoice and customer of a topic default to an organization,
  the recipient to a person. A person's name is split into first and last
  name in one place now (it used to be done slightly differently in three);
  an organization never gets name parts.
- A person picker for forms (#1677, from immoOS #1661/#1662): type to search,
  and if nobody is found, “create as person / organization” creates the
  contact on click and opens its card. First use: the relationships editor of
  a person — the relationship is now tied to the contact's id, so it survives
  a rename and tells two people of the same name apart (the name stays as a
  fallback for existing files and imports).
- Help cards (#1677, from immoOS #1658/#1665). Every card and every list has
  a question mark in its spine; it opens a help card right next to it. The
  card has two parts: “Our note” on top, written by the people using the
  installation (guests read only), and “How it works” below, shipped with the
  program and editable by administrators. Both are Markdown with the usual
  editor. If a card has tabs, the help belongs to the open tab and follows it
  when you switch. The question mark is coloured when there is something to
  read and pale when there is not.
- Help texts can point at the screen: `:ui:<id>:` and `:icon:<name>:` render
  the symbol of a control, `:feld:<i18n key>:` and `:bereich:<i18n key>:` the
  current label of a field or section — so a renamed label never leaves the
  help behind. A click on such a marker highlights the spot on the
  neighbouring card (and opens its tab if needed). The labelling mode
  (Cmd/Ctrl+.) copies the matching marker for whatever you click; the help
  editor has a symbol picker and completes label keys by their visible word.
  Markers are rendered in help texts only and never inside code or link
  targets.
- Shipped help texts live as Markdown files in `db/help/` and are imported
  with `bin/rails help:import` (runs on every deploy and container start;
  it never overwrites a text an administrator changed on the installation —
  `help:rueckstand` shows the differences, `help:export` writes the installation's
  texts back to the files). A first set of texts covers tasks, topics,
  knowledge cards and the task and person lists.

### Fixed

- Uploading a bank statement no longer fails with an error page when another
  upload is being cleaned up at the same moment (#1677; the clean-up of
  abandoned uploads, new in 0.6.0, looked at a file that had just been removed).

### Security

- The suggestion lists embedded in every person/organisation card (parent
  organisation, identifier counterparty) and the former list of all contact
  names in the relationships editor no longer reveal contacts the user may
  not see (#1677).

### ⚠️ Upgrade notes

- **Operator action:** run `bin/rails db:migrate` (two additive migrations:
  the `help_cards` table and its sync column) and then
  `bin/rails help:import` to load the shipped help texts. `bin/deploy` and the
  container entrypoint do both; the import is idempotent and never overwrites
  a help text an administrator changed on the installation.
- **New Stimulus controllers** (`help-link`, `hilfe-zeiger`, `icon-picker`,
  `dirty-mark`, `person-picker`): deployments that serve precompiled assets
  need `bin/rails assets:precompile` as usual, otherwise the question mark in
  the card spine does nothing.
- **Relationships between contacts are stored by id** (#1677). Existing
  entries keep working through their name; they pick up the id the next time
  the person's relationships are saved in the editor. Nothing to do.
- **Forks:** `shared/list_search` takes `i18n_key:` instead of
  `placeholder: t(…)` (the old form still works, it just is not addressable by
  a help marker). Tab names of fork-specific cards go into
  `hilfe.reiter.<kind>.<tab>`; help texts of a fork belong in `db/help/` next
  to the shipped ones.

## [0.6.0] - 2026-09-19

### Added

- The people list can show and sort names as “Last name, First name”
  (#1677, from immoOS #1656) — a toggle next to the familiarity filter. People
  without a recorded last name keep their title; organisations are never
  sorted by a last name.
- Settings → Token usage shows what the agent sessions consume (#1660): a
  total with cost per kind (input, output, cache written, cache read), broken
  down over time, by model and by task, for the last 7 to 365 days. Counted are
  model steps — every call, including tool calls and thinking steps — not the
  replies an agent posts; posted replies are a fraction of that. The numbers
  come from the agents' session transcripts and are imported nightly (or by
  hand with `bin/rails agent_usage:import`). List prices per model family are
  used and can be overridden per environment variable.
- Card stack building blocks taken over from the immoOS fork (#1674), for
  views and forks to build on: the click action `blade-stack#oeffneStattdessen`
  replaces a card in place (same slot, same width, no scroll jump, jumps
  instead if the target is already open); a card that manages its own width
  (`data-own-width`) keeps it across a refresh; any code can ask the stack to
  re-measure with a `blade-stack:relayout` window event; and `simple-tabs`
  accepts an `initial` tab and announces every change as
  `simple-tabs:gewechselt`.

### Changed

- A plain click on a wikilink now follows the same rule as every other link
  (#1674): it replaces everything to the right of the card it was clicked in.
  Until now a wikilink was the one exception and appended its target at the
  far end of the stack. Shift+click still asks via the menu — choose “at the
  end” there for the old behaviour — and Cmd/Ctrl+click belongs to the
  browser. A link may carry `data-target-query` to tell the target card where
  it was opened from. This is the last block taken over from the immoOS fork
  for `blade_stack_controller.js`; the wikilink branch is now shared code.
- The scalar master-data fields of people and organisations (first/last name,
  birth name, gender, salutation, academic title, ORCID, legal form) are now
  declared in one place, `KnowledgeItem::Stammdaten` (#1675). Export, import,
  re-index, merge, the update form and the create path all read that list;
  before, a new field meant nine edits in seven files, and a forgotten one
  lost the value silently. Forks that add such fields: add one line there
  instead of patching each site. `FileProxy.update` now rejects unknown field
  names with an `ArgumentError` naming them.

### Fixed

- Search finds names that consist of German stop words (#1677, from immoOS
  #1654). “WEG”, “Am”, “Bei”, “Zum” are dropped by the German full-text
  configuration, so a query made only of such words was empty and matched
  nothing in any section. In exactly that case the search now falls back to a
  plain text comparison.
- Search no longer fails on a query containing a colon before a word, such as
  “termin :morgen” (#1677). The quoted search text sat in the SQL string next
  to named bind values, and `:morgen` inside it was taken for a placeholder —
  the search ended in an error page.
- Picking a suggestion could select the wrong entry, or none, under load
  (#1677, from immoOS). Click and Enter looked the entry up by index in the
  *current* result list — if a newer search response had arrived since the
  list was drawn, the same index pointed at someone else. The list the user
  sees is now frozen for the pick. Affects the topic, title and source pickers.
- E-invoice amounts are consistent to the cent (#1675). XML amounts were
  formatted via floating point (64.125 → 64.12) while the gross total used
  decimal rounding (→ 64.13): for 0.75 h × 85.50 € the embedded XML said
  64.12 + 12.18 but 76.31 gross, violating EN16931 BR-CO-15 — a validating
  recipient rejects such an invoice. Line amounts are now rounded to the cent,
  VAT is computed and rounded per rate, and PDF and XML show the same figures.
- CAMT bank statement import no longer drops transactions (#1675): the
  placeholder `NONREF` was treated as a unique bank reference, so only the
  first such transaction of a statement was imported and the rest counted as
  duplicates. The payer-chosen `EndToEndId` is no longer used as a unique
  reference either — a standing order carries the same one every month and was
  skipped from the second month on. Transactions imported under the old rule
  are still recognised on re-import.
- Amount parsing understands a trailing minus (`12,50-`), the typographic
  minus (`−12,50`, previously read as a POSITIVE amount) and English grouping
  (`1,234.56`, previously 1.23456) (#1675). CSV bank import reads an unsigned
  amount together with a debit/credit column (`Soll/Haben`) correctly, and
  rows whose amount cannot be read are now reported instead of silently
  dropped.
- Franking cannot buy postage twice for the same document any more (#1675): a
  second submit (double click, back button, second tab) bought another stamp
  and deleted the first, paid one. A paid stamp is now never replaced
  silently — neither by another purchase nor by a dummy stamp; remove it
  explicitly first. A paid stamp that comes back without a voucher id is kept
  instead of being discarded after payment.
- Gmail sync no longer loses mails after a transient error (#1675). When
  fetching a single message failed (5xx, rate limit, timeout, auth), the
  error was counted but the history pointer still advanced, so that message
  was never requested again. The pointer now stays put until the run is clean;
  messages that can never be read (deleted, malformed) do not hold it back.
  Per-account fetch errors are logged by the sync job.
- Inbox items can no longer hang on “processing” forever (#1675): an unknown
  processor or a vanished actor now ends visibly as failed, and a recurring
  job marks items as failed whose worker died mid-run (e.g. during a deploy)
  so they can be started again.
- Saving a person no longer re-attaches them to a different organisation of
  the same name (#1675). Employer and logo are exported by title and were
  resolved again by “first match” on every save; with two entries of the same
  title an ordinary text edit silently moved the person. The reference is now
  only resolved when it is actually changed, and an ambiguous title is
  exported as UUID so a re-index cannot flip it either.
- Invoice numbers of invoices in the trash are no longer handed out again
  (#1675) — restoring such an invoice produced a duplicate number.
- Merging two people who share an address, bank account or identifier no
  longer fails or leaves dead references (#1675): invoices and documents that
  pointed at the discarded duplicate row are moved to its counterpart on the
  target first. Previously an invoice's foreign key aborted the whole merge
  with an error page.
- A user who has created content (topics, tasks, awaitings, knowledge) can no
  longer be deleted — the attempt ended in an error page and would have
  deleted their awaitings. Deactivate such users instead (#1675).
- A knowledge index run no longer overwrites the database from files that
  have not changed (#1675). The database has been the source of truth since
  the file became an export, but every run still wrote title, body, names,
  employer, logo, tags and aliases back from each file — anything changed only
  in the database in the meantime was lost. A file that actually changed
  still wins (the import case).
- API: updating `postal_addresses` / `identifiers` of a person keeps the rows
  that did not change (#1675). The old delete-all-and-recreate gave every row
  a new id on each read-merge-write cycle, while invoices and documents point
  at those ids — an invoice's foreign key turned the request into a 500, a
  document kept a dead reference. Removed rows now release their references
  explicitly (the document falls back to the automatic address).
- Bank statements of real size can be uploaded (#1675). The checked but not
  yet confirmed statement was kept in the session — a 4 KB cookie — so any
  real file ended in `CookieOverflow`. It now waits in a server-side file
  (`tmp/bank_uploads`, removed after import or after a day); the session only
  holds a random key.
- Deleting a topic no longer ends in an error page (#1675). Loose links go
  with it; time entries, invoices, documents, events and portal accesses
  block the deletion with a hint to deactivate the topic instead.
- A time entry that is already billed can no longer drift away from its
  invoice (#1675): on a draft invoice the line quantity follows the change,
  on a final invoice the change is refused.
- Long audio/video transcripts show their gaps (#1675). When a single
  10-minute chunk failed at Whisper (rate limit, timeout), it silently became
  empty text — a two-hour video could miss 20 or 70 minutes in the middle and
  still count as processed. A failed chunk is now retried once; if it still
  fails, the transcript and its timeline carry a marker with the time span.
- VR-Bank PDF statements with several pages: footer and header lines (the
  bank's imprint, “Kontoauszug Blatt 2”, the account's own IBAN) are no longer
  appended to the last transaction before the page break (#1675). They ended
  up in its purpose, made the own IBAN the counterparty IBAN, and changed the
  transaction's fingerprint. Year rollover (December → January, value date in
  the previous year, statements without an opening date) is now covered by
  tests.
- A full knowledge index run (Settings → Knowledge import after a successful
  import, `rake knowledge:reindex`) no longer treats replies without an export
  file as orphans. Replies migrated from task comments never had a file, and the
  run would have hard-deleted them. The same run also no longer crashes on
  items without a title (#1675).
- Replies that arrive while the connection is briefly down are no longer
  missed (#1653). Live updates only work while the websocket is connected, and
  nothing is replayed afterwards — so a reply posted during a deploy (which
  restarts the server), while the laptop slept or on a network change stayed
  invisible until a manual reload. The reply list now reloads itself after a
  reconnect and after a longer pause in the background; a half-typed reply is
  untouched.

### Security

- Fetching web addresses (web clip, Markdown import, title
  lookup, contact extraction) goes through one guarded fetcher, `SafeHttp`
  (#1675): internal addresses are refused — loopback, private networks,
  link-local incl. cloud metadata, also as the target of a redirect — the
  connection is made to the checked IP, responses are capped in size, and
  relative redirects are resolved everywhere (the Markdown import still had
  the bug fixed for the web clip earlier). Before, any URL supplied by a user,
  an agent or a mail was fetched and its body ended up in a readable entry.
- Icons fetched from the Lucide CDN are rebuilt from an
  allowlist of shape elements and attributes before being written as a view
  partial, and the package version is pinned instead of `@latest` (#1675).
  The file is server-executed ERB; it used to be written unfiltered.
- Settings → Users and Settings → Agents are now reserved for
  admins (#1675). Both only checked the `Actor` capability, which every human
  user holds — so a member or guest could issue an API token for any agent
  (agents see everything), change an admin's e-mail address and take the
  account over via password reset, or create, deactivate and delete users.
  Everyone can still edit their own profile (name, e-mail, password); role
  and active flag are admin-only. The rule also holds for cards restored from
  a `?stack=` URL. Installations with non-admin users should upgrade.
- The people list and the pinned list only show entries the
  user may see (#1677). Both load their entries in the view and did so
  without the visibility scope — a member saw every contact.
- The sub-addresses of a task or knowledge item now respect
  visibility (#1675). The main pages did, but about a dozen nested controllers
  (replies, comments, attachments, tags, mentions, sources, subtasks,
  dependencies, topics, history, anchors, highlights) loaded their parent
  unscoped: a member could read the replies of a task they cannot see, comment
  on it, or attach it to a topic of their own and thereby take it over. There
  is now one place for this (`ApplicationController#find_visible!`): not
  visible → 404, visible but read-only → 403 on any change; link targets
  (predecessor, subtask, mentioned item, topic) must be visible too.
  Putting something into a topic (task, awaiting, event, call, mail, inbox
  item, document) additionally needs write access there. Saving an awaiting no
  longer silently detaches the topics the user cannot see. `FileProxy` checks
  write access before the first file operation — previously a read-only member
  got a 403 while the file and git history had already changed. The API's
  `on_behalf_of` now also filters the single-record reads for awaitings,
  communications, inbox items and relations.

### ⚠️ Upgrade notes

- **Non-admin users lose access they should never have had** (#1675). If your
  instance has members or guests, review this before upgrading:
  - Settings → Users and Settings → Agents are admin-only. Members and guests
    can still edit their own profile (name, e-mail, password).
  - The nested pages of a task or knowledge item (replies, comments,
    attachments, tags, mentions, topics, history …) now answer 404 for records
    the user cannot see and 403 for changes to records the user may only read.
    **Viewers and guests can no longer reply or comment** in topics where they
    only have read access — writing a reply counts as a change.
  - Putting a task, awaiting, event, mail or document into a topic requires
    write access to that topic.
  Instances where every user is an admin are not affected.
- **A plain click on a wikilink now replaces the cards to its right** (#1674)
  instead of appending the target at the end of the stack. Shift+click → “at
  the end” gives the previous behaviour.
- **Users who created content can no longer be deleted**, and **topics that
  carry time entries, invoices, documents, events or portal accesses can no
  longer be deleted** (#1675) — deactivate them instead. Both used to end in an
  error page.
- **Operator action:** run `bin/rails db:migrate` as usual — one additive
  migration (`CreateAgentUsages`, #1660). A new recurring job
  (`inbox_stuck_reaper`, every 30 minutes) is picked up from
  `config/recurring.yml` on restart; pending bank statement uploads are kept
  in `tmp/bank_uploads` (created on demand).
- **Forks:** person/organisation fields added in a fork belong in
  `KnowledgeItem::Stammdaten` now (one line each); code that fetches URLs
  should go through `SafeHttp`; controllers that load a parent record from the
  URL should use `find_visible!`.

## [0.5.2] - 2026-09-16

### Changed

- Wikilinks follow the same rule as every other link (#1648, from immoOS
  #1643): hold Shift while clicking one and the menu asks where the card should
  go. A plain click still appends the card at the end of the stack.
- The quick-add form for a person (topbar) now starts with two options,
  "Person" and "Organization" (#1644). Person asks for first name, last name
  and gender; organization asks for the name and the legal form. The title of a
  person is built from the two name fields.
- Opening a card from a row or a link now needs only one modifier (#1642):
  hold Shift while clicking and a small menu asks where the card should go —
  replace to the right, open on the left, open on the right, or open at the
  end. The Alt combinations are gone; Alt+click now behaves like a plain
  click, and Cmd/Ctrl still belongs to the browser.

### Fixed

- Starting with an empty stack stays empty (#1648, from immoOS #1645). The
  history path brought the last open card back and even wrote it into the
  address bar; the guard from #1582 only covered the other of the two places a
  remembered stack comes from.

## [0.5.1] - 2026-09-15

### Added

- Organizations can have the legal form "GmbH & Co. KG" (#1610).
- Free, collapsible headings in the sidebar (#1612). Add them under
  Settings → Preferences in the sidebar layout, name them and drag them into
  place; clicking a heading folds everything below it, up to the next heading
  or the end of its area. Whether a heading is folded is saved in your
  preferences, so it is the same on every device, and the default for new
  users (#1500) carries headings over. The fixed "Recently opened" and
  "Overview" headings are gone; existing sidebars start without headings.
- Persons have a "Birth name" field (#1615), shown and editable in the
  person's details and when creating a person. The birth name is searchable
  like an alias: full-text search and the person picker find the person by it.

### Changed

- The copy icon on a card's spine now always copies the link to the card
  (#1617). Hold Shift while clicking to copy the wikilink instead — for tasks
  (`[[#123]]`), sources and knowledge items. Cards without wikilink syntax copy
  the link either way.
- "Close this card and all to its right" in the close menu on a card's spine
  is always available now, also on the first card (it empties the stack) and on
  the last one (#1631, from immoOS #1481). Clicking an entry in the sidebar
  opens a card again.
- Merging two persons or organizations asks first (#1631, from immoOS #1608).
  Picking the target shows what will happen — the source goes to the trash and
  becomes an alias, and how many links move over — and merges only once you
  confirm. The API (`merge_into`) still merges immediately.

### Fixed

- The search field at the top no longer shows odd suggestions like single
  letters (#1611). They came from the browser, which remembered every partly
  typed search because the field searches as you type; the field now opts out
  of the browser's suggestions.
- The focus view ("only this card") shows the card again instead of an empty
  area (#1613). The rule that trims wide cards at the edge of the next card
  (#1228) kept running in the focus view, where all other cards are hidden —
  a hidden neighbour counted as an edge at 0, so the focused card was cut away
  completely as soon as the stack scrolled. Hidden cards no longer count, and
  the focused card is never trimmed. It is also centred again, without a
  horizontal scrollbar: the stack's end spacer is hidden in the focus view.
- Merging two persons or organizations now also moves a customer portal access
  and the counterparty of bank transactions to the remaining entry (#1631).
  Before, both kept pointing at the merged-away entry in the trash.

## [0.5.0] - 2026-09-14

### Added

- Choose what opens when you start miolimOS, under Settings → Preferences
  (#1582). The dashboard stays the default, and still brings back the stack
  you last had open. You can also start with an empty stack, or with any page
  from the sidebar, such as Tasks or Knowledge. The choice applies when you
  open the address without a specific page, and after signing in; a link to a
  particular card still leads there, and clicking Dashboard in the sidebar
  still opens the dashboard.
- Without two-factor authentication set up, starting miolimOS first shows the
  Security card (#1582, from immoOS #1581) — after signing in, and once per
  session when you open the start page. After that you continue to your
  chosen start page. A link to a particular card still leads there, and the
  Dashboard entry in the sidebar is never redirected.
- You can change your own password, under Settings → Security (#1520). Until
  now only someone with user administration could set a password — for anyone,
  including you. Changing it asks for your current password: a session left
  open should not be enough to take over an account.
- "Forgot your password?" on the sign-in page (#1520). You get a link by email
  that lets you set a new password. The link is valid for 30 minutes and only
  once — it hangs on your current password, so setting a new one invalidates
  any link still lying around, including one someone else fished out of the
  same mailbox. It sets a password; it does not sign you in, so two-factor
  authentication still applies afterwards. The page answers the same way for
  an unknown address as for a known one, so it cannot be used to find out who
  has an account.

- Administrators can set the preferences a new user starts with (#1500). Save
  your own preferences, then adopt them as the default — anyone created after
  that starts there instead of with the built-in values. People who already
  have an account keep their settings, including the ones they never touched:
  the default applies when an account is created, not retroactively. "This is
  me" is never part of it; it says who someone is, not how their screen looks.

### Changed

- The documents list opens cards with the same clicks as every other list
  (#1576): click replaces what is right of the list, Shift opens beside it,
  Shift + Alt to its left, Alt at the end of the stack. Cmd/Ctrl + click no
  longer appends there (a leftover from before #1509); it is left to the
  browser like everywhere else. Shift + click on a list row no longer
  selects text in lists that open cards this way.
- The address block leaves out the country for domestic mail, as DIN 5008
  asks (#1604, from immoOS #1553). The country is still stored, and foreign
  addresses still show it.
- The active button in switches and filters is lighter, for WCAG AA contrast
  (#1604, from immoOS #1521).
- The message when a card fails to load says "Card" instead of "Blade"
  (#1604, from immoOS #1542).
- The people list no longer shows a "+" to append a person; use the click
  modifiers, as in every other list (#1604, from immoOS #1579).
- Lists of invoices no longer query the database once per row to tell whether
  an invoice is overdue (#1604, from immoOS #1597).
- The button at the top of the sidebar that collapses and expands it shows a
  menu icon instead of a chevron (#1598).
- Publishing a task or reply no longer types into an agent's session while
  it is in the middle of a step (#1586). The agent still sees the new item
  right away on its next check; the prompt itself waits until the session is
  idle — including while the agent waits for a background test or deploy run
  — and is dropped if the agent already picked the item up. A reply to the
  task the agent is currently working on still arrives immediately, so a
  correction can reach it before it deploys. The "Inbox prüfen" button always
  fires at once. After an hour of a busy session the prompt is sent anyway.
- The shortcut overview (`?`) is grouped under headings and now lists the
  mouse gestures too (#1576): the click modifiers for opening entries
  (click, Shift, Shift + Alt, Alt, Cmd/Ctrl), clicks on the spine, the
  width handle, Shift + mouse wheel and the right-click menus in text.
- The reply field now sticks to the bottom edge of the card (#1572). Going
  through a long answer point by point used to mean scrolling up and down
  between the passage and the input field, or opening the card a second time.
  The field stays in reach instead: scrolling up shrinks it by exactly the
  amount that would have slid out of view, down to two lines, and it stays
  that size until you scroll back — then it expands to the full draft again.
  It sticks over the replies area, which is where the answer you are replying
  to lives; scrolling past that into the task description or the item's own
  text leaves it behind, as before. An empty field sticks too, so you can
  start writing at any point.
- One rule for opening cards, everywhere (#1509). A click replaces everything
  to the right of the calling card, Shift adds one beside it, Shift+Alt adds
  one to its left, and Alt appends at the end of the stack; if the card is
  already open, it is brought into view instead of opened twice. Ctrl/Cmd is
  left to the browser ("open in new tab") — it used to be the append modifier.
  Holding Shift on a clickable row no longer selects text; in input fields and
  editable text, Shift+click still draws a selection as usual.
- The rows in the sidebar follow the same rule, but only with a modifier held
  (#1509). A plain click still navigates, the way the sidebar always has.
- The card widths in Preferences are listed in plain language instead of their
  internal names (#1500); the internal name stays as the row's tooltip, and an
  unknown card type still falls back to showing it.
- "This is me" moved to the top of the Preferences card (#1500) — it is the
  only entry there that says who you are; the rest says how things look.
- Changing another user's password now requires the admin role (#1520). Anyone
  who could manage users could previously set any other user's password,
  including an administrator's — everyone gets full rights on users by default,
  and only the *role* was protected. Everything else about user management is
  unchanged: names, addresses and the active flag can still be edited by
  whoever could edit them before, and you can still change your own password.

### Fixed

- "Discard" and "Analyze again" in the document import review do what they
  say (#1604, from immoOS #1537). Both were separate forms placed inside the
  confirm form, which browsers do not allow: they became submit buttons of the
  confirm form, so "Discard" created the document instead of discarding it.
  They are links now, and a test checks every view for forms inside forms.
- A link to a place inside a card now jumps there even when the card opens
  next to the current one, and brings a card that sits behind others in the
  stack into view (#1604, from immoOS #1566). If the place is in a hidden
  tab, that tab is shown.
- Date fields accept four-digit years only (#1604, from immoOS #1591).
  Without an upper limit, a mistyped year ran on to six digits before the
  field started over.
- "Settings" at the bottom of the sidebar is no longer larger than the other
  entries (#1599). Its label used 14px instead of the sidebar's 13px, and the
  gear icon, which fills almost its entire square, looked bigger than the
  other icons; it is now drawn slightly smaller in the same column.
- Clicking anywhere on a page no longer raises "Missing target element list"
  from the `[[` link and `[@` citation suggestions (#1580). The rich text
  editor takes over from these suggestion lists; when it did, the old lists
  failed to remove their click listener, and every later click ran into a
  list that was no longer theirs. They now let go cleanly, and a missing list
  simply counts as closed.
- The icons in the collapsed sidebar are centered again (#1574). The narrow
  sidebar was still as wide as it needed to be when a plus sign sat next to
  each entry; since those were removed (#1509), the icons sat off to the
  left. The collapsed sidebar is now 36px instead of 56px wide, and the
  icons stay in the same place when it expands.
- A large stack no longer freezes the page while it loads (#1573). Every
  text editor made the browser restyle the whole page: the library behind
  the editors rewrote its stylesheet each time one was created, even when
  nothing in it had changed, and each editor also brought its own copy of
  the same theme. On a dashboard with 25 cards and 46 editors that blocked
  the page for close to a minute; it is now down to a few seconds. The
  theme exists once per page, and re-mounting an unchanged stylesheet is
  skipped.
- The address bar shows the restored dashboard stack right away (#1573).
  Since the dashboard reopens your last stack on the server, the URL only
  caught up at the next change to the stack; until then it read just
  `/dashboard`. A stale stack kept in the browser tab could also add cards
  on top of the restored ones. Both are gone.
- Clicking a row in a list card no longer shifts the stack sideways (#1501).
  This is the same defect as the one below, on the other path: replacing the
  cards to the right of a list briefly made the stack narrower, the browser
  clamped the scroll position, and nothing put it back. Two things were
  missing here that the neighbouring paths already had — the end spacer that
  holds the free space on the right was swept up with the cards being removed,
  and the scroll position was never restored afterwards. Restoring it needs
  the spacer back *first*, otherwise the restore is capped against a container
  that is momentarily too narrow.
- Replacing a card no longer makes the stack jump back to the left (#1501,
  reported by immoos_builder). The cards being replaced were removed *before*
  the new one had loaded, and a network request sits in between: the stack
  briefly got narrower, the browser clamped the scroll position to the smaller
  maximum, and a clamped value is gone — inserting the new card afterwards did
  not bring it back. What you saw was the cards on the left unfolding again
  after every click. Loading now happens first, and removing and inserting
  happen together in one go. A failed load also no longer leaves the stack
  mutilated: previously the old cards were already gone and the new one never
  arrived; now everything stays and you only see the error.

### ⚠️ Upgrade notes

- **Old agent API tokens stop working** (#1499). The migration
  `DropLegacyApiTokenFromActors` drops `actors.api_token_digest` and
  `actors.api_token_last_used_at`. Before running it, give every agent or
  integration that still sends its old token a named token (Settings → Agents
  → "Token erzeugen") and switch it over; the agent's token list shows when
  each named token was last used. The migration cannot bring the old tokens
  back.

### Removed

- The single legacy API token per agent (#1499). Agents now authenticate only
  with named tokens (Settings → Agents), each with its own expiry, usage
  trail and revocation. All agent tokens were rotated; the old ones no longer
  work, including any copies of them. A newly created agent gets a named token called "Standard",
  shown once. "Rotate token" is gone: create a new named token and revoke the
  old one instead. **Upgrading:** any integration still sending an old agent
  token must switch to a named token before migrating.
- The plus buttons for appending a card, in the lists and in the sidebar
  (#1509). They were the predecessor of the click modifiers, which now do the
  same thing from the row itself.
- The "Sidebar click" preference (#1500). Whether a sidebar click navigates or
  appends is no longer a setting — a plain click navigates, a modifier
  appends.
- The automatic topic classifier for emails and imported documents (#1546),
  along with the local Ollama service it ran on. It guessed a topic from the
  text and either assigned it or offered it for confirmation; the guesses were
  not good enough to be worth the machine it needed — a permanent 1.6 GB of
  memory on a host that is short of it. Topics assigned so far stay untouched,
  and topics can be set by hand exactly as before. The "Classify" button, the
  suggestion banner on an email, and the `communications:classify_all` task
  are gone.
- The local Ollama fallback in the LLM client (#1546). Text work has run
  through Anthropic throughout; without an API key the client now says so
  instead of quietly reaching for a local model that is no longer installed.

## [0.4.2] - 2026-08-31

### Fixed

- Typing no longer gets interrupted when a field saves itself (#1496). Saving
  one field often makes the server re-render the whole card, which replaces
  every field on it — including the one being typed in, and a replaced field
  cannot keep the cursor. Both the position *and* the typed text are now
  carried across the replacement, back to the field being worked on rather
  than the one that was saved. Where the server genuinely changed a value —
  formatting an amount, filling a dependent field — the server still wins,
  so a correction is never overwritten by half-typed text.
- Date fields save when you leave them, not while you are still typing
  (#1496). A date field reports a change as soon as a complete date stands
  there — which, when editing the day of an existing date, is immediately —
  so it saved mid-entry and the field was replaced under the cursor. Nothing
  happens now until the field is left, and only if the value actually
  changed.
- Clicking a row opens a card again after the stack has been reloaded in
  place (#1496). The click paths asked a marker on the page body instead of
  whether a stack is actually there; a second, older instance disconnecting
  after the live one had connected wiped that marker, and row clicks went
  dead while everything else kept working. They now ask the fact, which is
  read fresh on every click.
- The stack no longer shows a vertical scrollbar that reveals nothing
  (#1496). A visually hidden file input escaped its card — hidden elements
  are positioned absolutely, and without a positioned ancestor inside the
  card body it was laid out far below the card's end, inflating its height.

## [0.4.1] - 2026-08-31

### Added

- Podcast episodes can be transcribed straight from their audio address
  (#1492). A podcast that would not transcribe turned out to be a YouTube
  problem, not a podcast one — and nearly every podcast also lies in an open
  feed as a plain audio file, the very file the streaming apps play. That
  address can now be dropped into the inbox and takes the same route as a
  video: cost shown first, then transcription, speaker separation,
  timestamps, summary and a source entry. The duration for the estimate is
  read from the file's header while it still sits on the far server, so the
  question comes before the cost, not after it.
- The sidebar entry belonging to the open stack is now visible at a glance
  (#1496). It was one shade of dark grey on another — a step you had to look
  for. It is now a light strip across the full width of the bar, in exactly
  the colour of the surface the cards lie on, so the entry and what it opened
  read as one surface.

- On a phone, tapping the card counter in the top bar now shows which cards
  are open (#1453). The number said how many; it took swiping through the
  whole stack to find out which. The list carries each card's own mark and
  spine colour — taken from the card itself, so it cannot drift from what is
  on screen — highlights the one you are looking at, and jumps to any of
  them on tap.

### Changed

- Off-site backups now keep database dumps and the signing key for 60 days
  but the bulky data archives for 7 (#1472). The old rule kept everything for
  60 days, which meant 60 full copies of a directory that barely changes —
  about 28 GB, three times the free tier of the off-site provider, and the
  cap was reached. ⚠️ **Upgrade note:** a data set older than a week can no
  longer be restored *completely* from the off-site copy — the database can,
  its attachments cannot. Both retentions are configurable
  (`OFFSITE_RETENTION_DAYS`, `OFFSITE_DATA_RETENTION_DAYS`).

- The height of a card-stack page is now defined once instead of being
  repeated in every template (#1453). It was written out seventeen times,
  identically — and a number written seventeen times eventually stops
  matching itself. In the property-management fork it already had: nine
  pages carried a different value because they were added later and one at
  a time, and when a mobile layout fix was measured on one of those pages,
  that discrepancy ended up in a rule meant for all of them. A test now
  keeps the height out of the templates.

### Fixed

- Arrow keys now scroll the card you just moved to (#1486). Which card they
  scroll is decided by keyboard focus, not by which card is marked active —
  a mouse click sets that focus in passing, the keyboard shortcut never did.
  Moving between cards now takes the focus along.
- The outermost card collapses fully onto its spine again (#1487). A strip of
  its content stayed behind and covered the spines of the cards after it. Two
  causes: the stack geometry was calculated from a width measured before the
  card had finished resizing, and a card wider than the workspace was pinned
  to the far left, where every other pin slot lay to its right. Widths are now
  watched for actual change instead of guessed at, and a card that cannot fit
  is no longer pinned at all.
- A clipped page no longer picks up a reader comment instead of the article
  (#1485). On many sites every comment is marked up as an article in its own
  right — which is correct — so "the longest article on the page" found a
  comment while the piece itself sat in plain containers. Comment sections are
  now left out, and a marked-up article only counts as the article if it
  carries a real share of the page's text.
- The "close this card and all to its right" command is now correctly
  disabled on the leftmost card (#1496). It was disabled one card too far to
  the right, so the one case where it empties the whole stack stayed allowed.
- The browser test suite is usable as a whole again (#1496). Run one by one
  every file passed; run together, dozens of tests failed with timeouts, and
  a different set each time. `driven_by` re-registers the driver and silently
  discarded the configured timeouts, so pages that load their controllers as
  many small files were given five seconds. Measured on the same suite: 2
  failures and 39 errors before, none after.

- A clipped article keeps the author note at its end (#1471). It sits in the
  article's own footer, which is what that part of the markup is for — but
  the same footer often holds "more on this topic" links, which is why
  footers were dropped wholesale. Only footers belonging to the article are
  kept now, and only the parts of them that read like prose, so the author
  note comes through while the teasers and the sharing row do not.
- Clipped articles no longer lose whole sections (#1471). Not every site
  marks its paragraphs as paragraphs — some wrap them in plain containers,
  and everything set that way was dropped. On one article that cost three
  entire sections: their bold sub-headings came through, the text under them
  did not, which is what made the clip look torn apart. Such containers now
  count as paragraphs when they read like one — enough text of their own,
  nothing else nested inside, and not mostly links, which is how the
  "more on this topic" boxes give themselves away.
- A clipped page gets its source entry again (#1471). The identifier for the
  source is built from the page title, cut to a fixed length — and when the
  cut fell inside a word it left a trailing hyphen, which the source refused.
  The failure was swallowed: the clip was saved, no source appeared, and the
  reason existed only in a log line. The identifier is now tidied after
  cutting, and a source that still cannot be created records why, on the
  inbox item where it can be seen. An author given as a web address — some
  sites name their social-media page there — is no longer stored as a
  person's name.
- Pages that redirect to a relative address can be clipped again (#1462).
  Many sites answer a short link with a redirect to a path rather than a
  full address — which the standard allows — and the import broke on it
  with "not an HTTP URI". The message pointed at the protocol, which was
  never the problem: HTTPS worked all along. Redirects are now resolved
  against the address they came from, and a redirect that leads somewhere
  unfetchable (a mail address, say) or nowhere at all says so plainly.
- On a phone, the card spine now sits flush against the top bar (#1453). The
  stack pulled itself upwards to sit flush against the edges, but there was
  nothing to pull against: 8 of the spine's 36 pixels ended up behind the
  top bar, and since its contents are centred in the full height, they sat
  too high in what remained. The stack now begins exactly where the top bar
  ends — no strip of unused space between them — and sits flush against both
  side edges. The single pixel of asymmetry underneath — the
  spine's dividing line counts towards its height but not towards the area
  its contents are centred in — is evened out as well.

## [0.4.0] - 2026-08-20

### ⚠️ Upgrade notes

- **`invoices.due_date` is gone.** A document no longer has one due date —
  it has any number of payment obligations, each with its own. Anything
  reading that column must read the obligations instead; the shipped
  migration moves every existing due date into one obligation, losing
  nothing.
- **`invoices.payment_status` is now derived and may be NULL.** It is no
  longer written by hand, and a document without a payment obligation has
  no payment status at all — which is the point: it can then appear in no
  list of open items. Filters written as `payment_status = 'offen'` keep
  working; anything assuming a value is always present must cope with NULL.

### Added

- A transcript can now be taken from a video's subtitles instead of its
  audio (#1410). Where a video's sound cannot be fetched at all — some are
  simply refused — the subtitles are usually still there, and where the
  audio could be fetched they are the cheaper route: no download, no
  transcription cost. The original language is preferred over an automatic
  translation, which would only compound the recognition errors underneath
  it. Automatic subtitles arrive as a conveyor belt of words, so the
  existing post-processing pass runs over them and puts in the punctuation
  and paragraphs; the heading says where the text came from, since read off
  subtitles is not the same as transcribed from sound. Speakers are not
  told apart on this route — that still needs the audio.
- Long transcripts are now processed in several passes. A two-hour video
  runs to some 115,000 characters, and in a single pass the result could
  never come back long enough to satisfy the safeguard against silent
  summarising — so the improvement was discarded every time, without
  saying so.


- A document now records what kind of document it is (#1336). Incoming
  documents already had their type recognised on import — invoice,
  official notice, insurance policy, letter, contract — and then threw it
  away: everything filed as an invoice, indistinguishable afterwards. The
  type is now kept as a document type of its own, shown as a badge in the
  invoice list and on the card, and correctable in the editor. It is
  deliberately separate from the existing kind (invoice/quote), where the
  number ranges, rendering and e-invoicing hang — a new value there would
  quietly falsify counters and filters. Existing documents are unchanged;
  an empty type simply means "not recorded". Notices and insurance
  policies are also recognised as their own types on import now instead
  of collapsing into "other"; they still file as a document record only,
  without becoming an invoice — a document that carries no payment
  obligation cannot be represented yet, and would show up as an open item.
  That is what the next step opens up. The list of document types is
  deliberately open-ended: a further type is one entry plus its two
  translations, no migration and no new code path. It is therefore stored
  under its name rather than as a number, so the database says `bescheid`
  instead of `1` and no numbering can drift apart between an installation
  and a fork. Recognition and the editor's drop-down read the same list,
  so a new type is added in one place and is immediately both recognised
  and selectable.
- An account card, automatic matching and an overdue view (#1337, fourth
  cut). Each account shows its balance together with the date that balance
  actually holds good for — up to the most recent booking, not up to today,
  which is exactly the answer missing when the last statement is three
  months old. Statements are read in from the card in two steps: what was
  recognised is shown first, and only then is anything written. Every
  transaction can be assigned to a payment obligation, in part or in full,
  or marked as deliberately unassigned — a loan instalment, an account fee,
  a transfer between your own accounts — so it stops asking for a decision
  without pretending to be settled. After an import, transactions are
  matched automatically, but only where a single obligation of the right
  party matches the amount exactly; anything partial or ambiguous is left
  alone, because a wrongly allocated payment does not announce itself. The
  party is looked for four ways, not one: the contact already linked to the
  transaction, a bank account on file, the creditor identifier printed on
  direct debits — where no recipient IBAN appears at all — and the exact
  name. Overdue is now a question asked of the payment obligations, so a
  document that establishes no claim can no longer appear as one.
- Bank statements can be read in from CAMT, CSV and PDF (#1337, third cut).
  Each upload is examined before anything is written: which account it
  belongs to, how many entries it holds, and — for PDFs — whether the
  balances add up. That last check is the point of the whole thing. A
  statement read out of a PDF, particularly a photographed one, can lose an
  entire line without any error being raised, and nobody notices until a
  settlement no longer balances. Opening balance plus every entry read must
  equal the closing balance, or the import is refused; forcing it through is
  possible but leaves a note on the statement, so a forced import never
  later passes for a checked one. Re-importing the same file changes
  nothing, even when periods overlap. Dates are validated rather than
  believed: an impossible date is discarded instead of guessed, while the
  30th of February that statements genuinely use as a value date is read as
  the end of that month rather than dropping the entry.
- Bank transactions can now settle payment obligations (#1337, second cut).
  A transaction settles an obligation, not a document — with four quarterly
  instalments on one assessment there would otherwise be no telling which
  one a payment cleared. Part payments, overpayments and refunds are all
  representable, and a transaction stays available until it is exhausted,
  not merely until it has been used once: a single transfer paying two
  invoices can be split across both. What cannot be represented is an
  allocation of money that never moved — a transaction cannot be handed out
  beyond its own amount, and a settlement must move money the same way the
  transaction did, so a refunded credit note is recognised as settled
  instead of quietly counting as unpaid. A remainder can also be written off
  without a transaction when the money is simply not coming. The settled
  amount of an obligation is no longer written anywhere by hand; it follows
  from the settlements, and the tick on the card records one rather than
  overriding the figure.
- Bank accounts, statements and transactions exist as records of their own
  (#1337, first cut). Bookkeeping against a bank account is not specific to
  any one trade, and it now lives here rather than only in the property
  management fork it grew up in. This cut brings the entities alone — no
  import formats and no matching of payments against what they settle, both
  of which follow. Transactions carry the sign the statement shows them
  with, remember which statement they came in on, can be marked as
  deliberately unassigned (a loan instalment, an account fee, a transfer
  between your own accounts) so they stop asking for a decision, and are
  protected against being imported twice by a fingerprint unique per
  account. A transaction can also point at the party it involves as a link
  rather than only carrying the name printed on the statement.
- Whether an incoming document becomes a record of a debt is now decided by
  the amount payable, not by what kind of document it is (#1338). Until now
  only something recognised as an invoice ever became one; an insurance
  policy with a premium or a land transfer tax assessment did not, although
  both plainly oblige you to pay. Anything carrying an amount now does,
  whatever it is called, and the kind is kept for filing as before. A
  document that merely sets out future payments still gets no obligation and
  so appears in no list of open items. Extraction was widened to match: it
  now reads the payment fields whenever a document obliges payment, takes
  the amount demanded rather than the largest figure on the page — the tax
  assessed, not the purchase price it is calculated from — and always
  records at least one line item, so a document can no longer end up at
  €0.00. A document carrying an amount whose due date could not be made out
  now records an obligation without a date rather than none at all: an open
  item with no deadline. It is not chased for payment — that still needs a
  date — but the amount no longer sits there unclaimed, missing from the
  open items, from the account card and from matching.
  On a document that is not an invoice, the breakdown of the amount is no
  longer headed "invoice items". The items themselves belong there as much
  as anywhere — they are what the amount is made of — but on an assessment
  or an insurance policy the word was simply wrong.
- A document can now carry any number of payment obligations — none, one or
  many (#1336). Until now a document had exactly one due date, which made a
  property tax assessment with four quarterly instalments, or an insurance
  policy paid in instalments, impossible to record. Worse was the opposite
  case: a document that establishes no claim at all — an assessment that
  merely sets future prepayments, a contract, a bank statement — still
  carried an amount and a date, and therefore appeared as an open item and
  as overdue. A payment obligation is now its own thing, with its own
  amount, due date and label ("instalment 2 of 4"), and a document without
  one is simply not an open item. Nobody has to remember a rule for that to
  hold.
  The obligation knows who it belongs to and which document announces it,
  which keeps the two apart: an assessment can announce instalments that
  belong to a lasting arrangement elsewhere, without claiming them itself.
  Amounts are signed by the direction the money moves as seen from here, so
  a credit note settled by a refund is recognised as settled rather than
  quietly counting as unpaid. Settlement is recorded as an amount, not a
  flag, so an obligation can be partly settled.
  Consequently the document's own due date is gone — with four instalments
  there is no such thing — and the card shows the next open one instead. The
  payment status is no longer set by hand but derived: open while anything
  is outstanding, settled once nothing is, and empty when there is no
  obligation at all. Existing documents migrate without loss: each one that
  had a due date receives exactly one obligation carrying it.
- Full search results as their own card (#1321). The quick search in the
  top bar stays the fast glance — it still shows the first eight rows per
  category — but it no longer hides how much it left out: press Enter, or
  use the new "Show all results" row at the bottom of the drop-down, and
  the complete result set opens as a card in the workspace. It is grouped
  by entity as before, each section carrying its true hit count in the
  header. Sections start collapsed, so you open the one you actually
  want; long sections load twenty rows at a time. The search term travels
  in the card's id, so a reload or a bookmarked workspace brings the same
  results back.
- Search now covers documents, invoices, topics, sources, follow-ups and
  the inbox, and it reads the body of a message, not just its subject
  (#1321). Before, a letter was only findable through the text of its
  body note — and then showed up as a knowledge hit rather than as the
  document it belongs to.
- Back/forward arrows in the top bar, left of the search field (#1198):
  they step through the workspace's history like a browser — a card just
  closed comes back, a card that replaced several others is undone to
  the replaced set. Only visible on pages with a card workspace; greyed
  out when there is no step in that direction. Same mechanics as the
  existing Alt+←/→ shortcut and the arrows on the knowledge workspace,
  which both stay.


- The quick person form in the top bar now also asks for gender (#1267).
  It is optional and empty stays "not stated", but filling it in right
  away is what lets a letter open with "Sehr geehrte Frau Schnell"
  instead of the neutral form — the create path already accepted the
  value since #1090, only the field was missing.

- "Complete contact data" now also takes pasted text (#1250): the card
  tool that used to need an imprint URL accepts a copied email signature
  or business card just as well, and fills the same empty fields. Values
  with a checkable shape — email address, phone, fax, VAT ID — must
  appear in the pasted text itself, so a smoothed-over digit or an
  invented address cannot slip in; a differently written but identical
  phone number still passes. Fetching a page stays lenient, because
  imprints often obfuscate addresses and resolving that is a gain.

- `ops/export-instance-keys.sh` collects the keys of every instance on the
  machine into one directory, named after the instance they belong to
  (#1220). `config/master.key` and `config/credentials.yml.enc` are
  deliberately kept out of git and out of the backup, so their only second
  copy is whatever the operator puts in a password manager — this makes
  assembling that copy a single command instead of a hunt. Instances that
  keep their secrets in a `.env` file are included; the copies are
  owner-readable only and the script says to delete them once they are
  filed away.

### Fixed

- A failed audio download no longer passes for a finished transcription
  (#1410). When a video's audio could not be fetched, both transcription
  paths quietly turned that into an empty transcript: the work was recorded
  as successful, the knowledge item was created with the video's details but
  no text, and the inbox item counted as processed. What you saw was a
  missing transcript and no reason for it — the reason existed only in a log
  line. Now the failure carries through: the download reports what actually
  went wrong (blocked, unavailable, no network), the inbox item shows that
  reason and can be run again, and a transcription that produced no text at
  all is no longer counted as one.


- Adding a card no longer drags the card shelf along (#1283). When the
  stack was scrolled so that space was left on the right, a quick-add
  used to scroll it back until the space was filled and the new card sat
  flush right. The position now stays put and the card is simply
  appended — the shelf only moves when that is what it takes to show the
  new card, and then only as far as needed. Refreshing a card leaves the
  position alone entirely: a refresh replaces the card in place, which
  looked like an append to the observer that watches the stack.


- Wide cards no longer peek out to the right of the front card (#1228).
  When the workspace is scrolled all the way left so that only spines and
  the front card remain, a card that is wider than the front one used to
  stay visible past its right edge — stacking order decides who is on
  top, not how far they reach. Each card is now clipped at the left edge
  of the card in front of it, which is a no-op whenever cards sit side by
  side without overlapping.

- The daily operations report no longer cries wolf about changed instance
  keys (#1220). Several instances on one machine share the report's state
  file, and they recorded their key fingerprints under the same generic
  labels — so each run overwrote the other's entry, and since the
  instances hold different keys, every run reported a change that had
  never happened. Exactly the daily false alarm this report exists to
  avoid. Entries now carry the instance name, and the alert names the
  file's path, so it is clear which key is meant.

- Uploading a logo on a person or organization works again (#1211): the
  upload form was missing its multipart encoding, so the file arrived as
  a plain string, the server errored, and the card showed "Content
  missing" instead. Now guarded server-side as well, and covered by a
  browser test that uploads through the real form.

- Editing a task title is no longer interrupted by live updates (#1175).
  The card header refreshes that mirror status, WIP marker, and title
  changes into every open card used to replace the whole header — kicking
  the cursor out of the title field mid-typing whenever an agent's inbox
  run touched the task (WIP marker on, comment, done, WIP marker off: four
  kicks per run). The header now morphs instead, which leaves the focused
  field — value and cursor — untouched and updates everything around it.

## [0.3.5] - 2026-07-27

### Added

- Letters can name their addressee freely (#1171, adopted from immoOS #1069):
  an optional "addressee in the address window" field on the letter replaces
  the recipient's registered name in the DIN address window — "Eheleute
  Mustermann" instead of the single person the letter is technically linked
  to. The address still comes from the linked recipient. Deliberately no
  derivation from matching surnames: that guesses wrong for siblings, flat
  shares, and double names — on the envelope of all places.

- Letters with a "Zahlbetrag" info-block field now render a GiroCode
  (EPC payment QR) below the letter text, with IBAN/BIC taken from the
  issuer's identifiers or first bank account — same mechanics as on
  invoices (#1171, adopted from immoOS #1157).

- People and organizations can now carry a logo (#1168): upload it in the
  card's master-data section (stored as a regular image entry, removable
  without deleting the image). The letterhead of generated documents shows
  the issuer's logo instead of the plain name when one is set.

- Ctrl+click (Cmd+click on the Mac) on a list item appends its card to the
  workspace — same as the plus icon — instead of replacing the current card
  (#1151).

- Ctrl+double-click on a card's resize handle adopts the card's current
  width as the new default width for that card kind (saved to Settings →
  Preferences); a plain double-click resets to that default (#1152).

- Holding Ctrl while dragging a card's resize handle inverts the direction:
  moving the mouse left makes the card wider. Useful for the rightmost card,
  where the window edge leaves no room to drag right (#1154).

- Autosave fields now confirm what they do. Fields that save on leaving them —
  invoice amounts, task fields, document metadata, and the like — briefly show
  a green check mark at the field once saving succeeded, and keep a red border
  (with an explanatory tooltip) when it failed, until the value is changed
  again. One mechanism covers every autosave field in the app (#1114).

- The top bar is now customizable per user (Settings → Preferences → Top bar):
  every icon — the quick-create row, the time timer, dark mode, keyboard
  shortcuts, labeling mode, and the diagnostic snapshot — can be placed in the
  left zone (after the search field) or the right zone in any order, or hidden
  entirely. Search, your name, and logout always stay. Works exactly like the
  sidebar editor: drag between the columns, reorder within, reset to default
  (#1109).
- Merging duplicate people and organizations. When the same real person got
  recorded twice — typically because the mail sync auto-created a contact for
  an address that had been removed from the "real" entry — the duplicate's
  card now offers "Zusammenführen in …". Picking the target moves everything
  the duplicate holds (contact points, addresses, bank accounts, identifiers,
  communications, mentions, relations, affiliations, source authorship, notes
  body) onto the target, keeps the duplicate's name as an alias so existing
  `[[wiki links]]` keep resolving, and puts the emptied duplicate into the
  trash. The API endpoint `POST /knowledge_items/:uuid/merge_into` performs
  the same full merge (it used to move source authorship only) and returns a
  per-category report of what moved (#1075).

- Gender and salutation on people. A person carries an optional gender
  (female / male / diverse, blank means not stated) and an optional free-text
  salutation. A letter that has no salutation of its own now derives one from
  its recipient — "Sehr geehrte Frau Mustermann" instead of the blanket
  "Sehr geehrte Damen und Herren" that every letter used to open with. The
  free-text field always wins, because a catalogue cannot spell "Liebe Anna"
  or "Frau Prof. Dr. Meier"; where nothing is stated, the neutral form stays.
  Both fields travel in the Markdown front matter like the rest of the master
  data.

- Academic title on people. A person carries an optional free-text academic
  title ("Dr.", "Prof. Dr.") as its own master-data field. It appears in the
  derived letter salutation ("Sehr geehrte Frau Prof. Dr. Meier") and in the
  name line of the DIN address window ("Prof. Dr. Erika Meier"). Like gender
  and salutation it travels in the Markdown front matter.

- Register court and commercial-register number as their own ID types on people
  and organisations. They are two fields, not one: an HRB number is only
  unique together with the court that keeps it, and letterheads and invoices
  quote the two separately. Completing contact data from an imprint now splits
  the register line accordingly ("Amtsgericht Lübeck HRB 12345" becomes a
  *Registergericht* and a *Handelsregisternummer*); a wording it cannot parse
  is still kept whole, so nothing is lost (#1094).

- Operations monitoring for self-hosted installs. `ops/watchdog/` carries a
  cron-driven watchdog that probes every known instance on `127.0.0.1/up` and
  reports the *transition*: a service that once answered and stopped is loud,
  one that has never answered stays silent, and a service still down does not
  repeat itself. `rails ops:daily_report` mails a daily operations summary
  (services, database backup, unpushed commits) — it is sent every day even
  when everything is green, so that its absence is itself the alarm.
  `rails ops:report_preview` prints the same report without sending it.
  It no longer warns about an access token nearing expiry — that token is
  refreshed automatically, so the warning would have fired on every healthy
  day, and a daily alarm without cause is how monitoring gets ignored. The
  report also watches the instance keys — `config/master.key` and
  `credentials.yml.enc` are deliberately kept out of the backup (putting them
  in the data archive would let one passphrase unlock both data and keys), so
  their only second copy is whatever the operator stored elsewhere; the report
  records a fingerprint and speaks up when it changes, because a rotated key
  silently invalidates that copy. It also checks its own delivery path — an expired Google credential
  silently disables *all* outgoing mail, including portal magic links — and
  falls back to filing itself as a knowledge item when the mail cannot be
  sent (#1076).
- The nightly backup now includes the instance data directories, not just the
  databases. Attachments (invoices, settlement documents, meter photos,
  profile images) live in the file system with only their path in the
  database, so a database-only backup restored into a fresh machine would
  have produced a complete-looking database full of references to files that
  no longer exist. They are archived in the same run and under the same
  timestamp as the dump — a restore from two different points in time is
  worse than one known to be inconsistent — encrypted before upload and kept
  off-site only, since a second local copy of local files protects nothing.
  Exclusions are set per directory: a data directory whose git history is the
  only copy keeps it (the app serves per-note version history and restore from
  that repository), while one mirrored to GitHub leaves it out. The restore
  procedure is documented in `ops/backup/DISASTER_RECOVERY.md` (#1076).
- Postal addresses can carry a validity period (`valid from` / `until`, either
  side optional). A person who moves keeps the former address on record while
  letters go to the one valid today — `mailing_address` and `primary_address`
  pick among the addresses valid on a given date, and select none at all when
  none is valid. An empty address field is the signal that something is
  missing; a silently substituted expired address looks right and goes out
  wrong. Existing addresses have no period and stay unlimited. The period is
  editable in the address editor and travels through the API (#1073).

- `ops/fresh-clone-check.sh` runs the suite in a throwaway clone. The deploy
  gate runs in the working checkout — with the gitignored key files, a grown
  `tmp/`, and the calling shell's environment — so a test that silently
  depends on any of those is green there and red for anyone who clones the
  repository. Two such tests were found on the same morning; both would have
  shown up here (#1076).

### Changed

- All user-visible texts now speak plain language instead of internal
  component names (#1115): the dashboard panel "Prozess-Edge" is now "Nächste
  Schritte & Wartepunkte"; "Card"/"Blade" became "Karte", "Stack" became
  "Arbeitsfläche", "Spine" "Kartenrücken", "Trail" "Schritt", "Work-Tree"
  "Gliederung", the render modes are now "Dokument-Ansicht"/"Zweck-Mittel-
  Ansicht"/"Leseansicht"; "KI"/"Item" is now "Eintrag", "Wikilink"
  "Verknüpfung", "Highlight" "Hervorhebung", "Topic" "Thema", "Pin"
  "anheften"; admin terms like "Capabilities" ("Berechtigungen"), "Owner
  (Actor)" ("Gehört zu (Konto)"), "Diagnose-Snapshot" ("Diagnose-Bericht")
  and "Quickadd-Picker" ("Schnellanlage-Auswahl") follow suit. Internal
  names in code and IDs are unchanged, and previously hardcoded texts
  (card close menu, keyboard-shortcut help, history panel title, multi-
  instance badge, PDF tooltip) moved into the locale files.

- The card-width preferences (Settings → Preferences) now use the same kind
  names the workspace actually looks widths up under: "source" became "src",
  "list_tasks" "list:tasks", "topic_list" "list:topic" — under the old names
  these settings never had any effect. Saved preferences are migrated
  automatically; the never-used "list_default" entry was dropped (#1152).

- List entries that are open as a card in the stack are now marked in one way
  only — the red colouring. The older marker (bold plus a chevron button that
  was injected at the start of the row and visibly indented it) is gone (#1067).
- Clicking an entry that is already open as a card jumps to that card instead
  of opening a second copy. This used to depend on the click happening inside a
  list blade, so rows shown inside a normal card (invoices on a person, for
  instance) opened a duplicate every time. The plus icon still adds another
  copy on purpose (#1067).
- Closing a card leaves the rest of the stack where it is. The cards to the
  left keep their scroll position instead of sliding along, and only the cards
  to the right move up to fill the gap. The focus follows only when the closed
  card actually held it — then to the card on its right, or, if there is none,
  to the one on its left. Closing a background card no longer pulls the focus
  away from the card you were working in, and the click on the closing cross
  itself no longer focuses the card it is about to remove (#1091).
- This now holds in every situation: when the remaining cards to the right are
  not wide enough to fill the viewport — or the closed card was the rightmost —
  an invisible placeholder at the end of the stack keeps the scroll width, so
  the cards on the left stay put and free space simply opens up on the right.
  That free space is a real place: you can scroll into it and back out, and
  closing cards from the left keeps growing it. It fills back up continuously
  as cards slide in front of it while scrolling left — never with a sudden
  snap — and shrinks only when newly opened cards take its room. Plain
  scrolling creates it too: swiping left past the last card shelves one more
  card per gesture into the spine pile on the left, growing the free space on
  the right until only the rightmost card remains open; swiping back unshelves
  them one by one (#1091).

### Fixed

- Amount inputs now understand both decimal conventions (#1171, adopted from
  immoOS #1170). All amount parsing goes through one comma-aware parser:
  "1.234,56" used to become a payment QR code over 1.23 € (the GiroCode
  field), and silently fell back to 0 in invoice lines and printable
  amounts; "1.234" without decimals is still read as a thousands separator.

- With very many cards on the workspace, shelving now works all the way to the
  end: card spines pack tighter as soon as the spine piles plus the widest card
  would exceed the container, so the rightmost card always collapses down to
  its spine and no spines disappear behind an open card any more. Previously
  the fixed 28px spine offsets grew wider than the viewport, leaving part of
  the rightmost card's content standing and hiding newly shelved spines behind
  it. The outermost card always keeps a full-width spine slot when it docks on
  the right, so it reads as a proper spine rather than a few-pixel sliver of
  content — only the deeper pile slots shrink. Card layout is also re-synced
  after each card finishes loading — the initial layout used to measure cards
  before their content arrived (#1167).

- The topbar search field no longer erases itself while typing. Since the
  quick-create controller moved onto the whole header (#1109), its
  after-submit cleanup also caught the search form: every debounced search
  request reset the field mid-typing while the results kept showing the hits
  for the text typed so far. The cleanup now only targets forms inside the
  quick-create slots (#1161).

- Saving a person without touching their contact data no longer wipes it.
  Internal saves that did not carry contact points, affiliations, or
  relationships — marking a person as superseded, for instance — silently
  deleted all three from the person. Absent data is now left untouched;
  explicitly clearing the last entry in the editor still deletes it (#1075).

- The red marking now also reaches entry types whose stack prefix differs from
  their kind (`inbox_item`, `tree_focus`, `topic_props`, `tag_list`): the
  highlight derived the id from its own second copy of the kind-to-stack-id
  table, which only knew a few special cases, so those rows never turned red.
  Both paths now read the one routing table (#1067).
- "Complete contact data from a URL" in the card toolbar is usable again. Its
  form was a plain `<details>` panel that stayed inside the card's scroll box,
  so it was cut off or covered by the card next to it and the submit button
  could not be hit. It now uses the same detached popover as the other card
  tools (#1093).

- Docker Compose now persists the application's files, not just its database.
  The `web` service had no volume at all, so everything written to disk lived
  inside the container: the knowledge Markdown and — the part that cannot be
  reconstructed — every attachment. A container rebuild left a
  complete-looking database full of references to files that no longer
  existed, without an error. Two named volumes now cover the data path and
  Active Storage (#1060).
- The daily operations report no longer prints key fingerprints. They are kept
  in its state file, where the comparison happens; the report only says whether
  a key changed. What the reader needs is the answer, not the value (#1076).
- The disaster-recovery runbook now produces an instance that actually works.
  Rehearsing it end to end for the first time showed two defects that only
  surface *after* a restore: `pg_restore --no-owner` leaves the tables owned by
  whoever ran it, so the application — connecting as its own database user —
  got `permission denied` on data that was fully present; and the `cache`/
  `queue` databases are deliberately not backed up but still required, so the
  restored instance booted, answered its health check, and then failed on the
  first background job. Both steps are corrected and verified, and the runbook
  gained a section on rehearsing safely on a live machine (#1080).
- The test suite no longer depends on `MIOLIMOS_HOST` from the calling shell.
  Tests that assert on link handling were written against the default host, so
  running them with a different one — anyone self-hosting under their own
  domain, or a deploy script that exports the instance host before its test
  gate — turned the suite red with nothing wrong in the application. The test
  environment now pins the host (#1076).
- The daily report now also reports the mirror case: a production database — or
  an instance data directory — that exists on the machine but is covered by no
  backup at all. The nightly job can
  only miss what it knows about, so a newly created instance database is simply
  never dumped — no error, no log line, nothing to notice. Coverage is derived
  from what the last run actually did (its log), not from the list in the
  script: a list says what was intended, a log says what happened (#1076).
- The nightly database backup now tells "not created yet" apart from "was here
  yesterday". A database listed for backup that has since been renamed or
  dropped used to be skipped as silently as one that does not exist yet, and
  the run still finished with `errors=0` — so a production database could fall
  out of the backup unnoticed. A missing database that has an earlier dump on
  disk is now reported as `MISSING` and fails the run (which also trips the
  dead-man's switch); one with no history stays silent as before. Added
  `ops/backup/selftest.sh`, which exercises both cases without a database
  (#1064).
- Returning to the dashboard no longer rebuilds the card stack from scratch:
  the server now renders the last open stack from the stored snapshot instead
  of shipping only the dashboard blade and letting the browser re-fetch every
  other card one after another. One request instead of N, and no second build
  flashing over the cached page. An explicit `?stack=` (or a legacy `?task=`
  link) still wins (#1066).
- Docker Compose now actually works on `http://localhost:3000`: production mode
  forced SSL unconditionally, so the documented local start redirected to an
  HTTPS endpoint nobody serves, and Action Cable rejected the http origin.
  `force_ssl`, `assume_ssl` and the Cable origin now follow `MIOLIMOS_PROTOCOL`
  (default `https`, so proxied installs are unaffected); `MIOLIMOS_CABLE_ORIGINS`
  overrides the origin list when the browser sends a port (#1060).
- @-mentions treat `-`, `_` and spaces as equivalent when resolving the actor:
  `@immoos-builder` now finds the actor named `immoos_builder` instead of
  rendering a missing-pill without notification (#1058).
- Bolded @-mentions (`**@slug**`) now create an actor mention: the raw-body
  scan that feeds the agent inbox missed mentions directly behind emphasis
  markers, so the pill rendered but the mentioned agent was never notified
  (#1058).
- The PDF stack card no longer 500s on non-ASCII titles (`·`, umlauts):
  the base64url payload is now forced to UTF-8 with an invalid-encoding
  guard (#1058, adopted from immoOS #1042).
- Stack-highlight opt-out: elements marked `data-stack-no-highlight` (e.g.
  nested deeplinks inside a clickable row) no longer tint their surrounding
  row (#1058, adopted from immoOS #1020).

## [0.3.4] - 2026-07-18

### Added

- Person and organization cards get an "Invoices" tab whenever the contact
  is party to an invoice (issuer or recipient): incoming invoices (contact =
  issuer) and outgoing invoices (contact = recipient) are listed as separate
  sections, each row opening the invoice in the blade stack (#972, adopted
  from immoOS via #1057).
- PDFs open in a stack card instead of a browser tab: the PDF action on
  document and invoice cards and the saved PDF versions ("Stände"/received
  documents) in the artifacts section now append an embedded PDF viewer card
  to the blade stack — with a stable stack id that survives reloads and
  stack restore, and a toolbar action to still open the raw PDF in a browser
  tab. Print view, signed PDF and ZUGFeRD keep opening in the tab (#1025,
  adopted from immoOS via #1057).

## [0.3.3] - 2026-07-18

### Added

- Organizations get an optional "legal form" field (GdWE, GmbH, UG, AG, GbR,
  OHG, KG, eG, e. V., sole proprietorship, other): a select on the
  organization's master-data section and in the create form. The value
  round-trips through the markdown frontmatter like the other person/org
  fields; only catalog values are accepted. Adopted from immoOS (#1031),
  where a GdWE legal form on a property's owner marks the property as
  WEG-divided — the fork drops its stopgap column with the next upstream
  merge (#1057).
- Rows in lists, trees and detail sections whose target is currently open as
  a card in the blade stack are highlighted in red, in addition to the spine
  chevron — a self-contained Stimulus controller watches the DOM; sidebar
  entries stay unchanged (#965, adopted from immoOS via #1057).
- `bin/rails gmail:setup` binds its OAuth loopback server to a fixed port
  when `GMAIL_SETUP_PORT` is set, so an SSH tunnel to a headless server can
  be established before starting the flow (#989, adopted from immoOS via
  #1057).
- Agent API bearer tokens are now stored only as SHA256 digests (like GitHub
  personal access tokens): a database leak no longer exposes usable tokens.
  Existing tokens keep working unchanged (they are hashed in place during
  migration); the plaintext is shown exactly once when an agent is created
  or its token is rotated — the agent settings page explains this and offers
  rotation if a token is lost (#1052).

- Two-factor authentication (TOTP) for the web login, opt-in per user: a new
  Settings → "Sicherheit" area enrolls an authenticator app via QR code,
  shows one-time recovery codes and lets you regenerate or disable the
  second factor; sign-in becomes two-step for enrolled users (password →
  code, with a 5-minute window), admins can reset a user's lost second
  factor from the user form, and both login steps are rate-limited
  (10 attempts / 3 minutes per IP) against brute force (#1051).

- List cards (tasks, notes, contacts, pinned, topics, tags, documents,
  invoices, communications, awaitings, inbox, history, time entries, sources,
  calendar, settings, dashboard) now carry the same card toolbar as detail
  cards — attach-to-dashboard, duplicate, reload, focus and close in one
  consistent icon row above the list header; the attach-to-dashboard button
  moves out of the individual list headers into the toolbar (#1049).

- When editing a template note (`vorlage:<type>` tag), the body editor shows
  a placeholder chip bar with the keys available for that template type —
  click copies the `{{placeholder}}` to the clipboard; document types add a
  hint that every info-block field is available under its label. Regular
  notes stay unchanged (#1036).
- Document and email templates get a visible management area (Settings →
  "Dokumentvorlagen"): templates are still regular notes tagged
  `vorlage:<type>` under the hood, but can now be created, opened and
  retired per type (letter, NDA, SEPA mandate, email) without knowing the
  tag convention; the area explains the `{{placeholder}}` mechanics and
  marks which template is active per document type. Email templates
  (`vorlage:email`) additionally appear as a picker in the "compose email"
  popover, prefilling subject ("Betreff:" first line) and body with
  `{{name}}`/`{{email}}`/`{{datum}}` resolved per recipient (#1036, #1027).
- On desktop, the close cross at the bottom of a card spine now opens a
  small menu instead of closing immediately: "close this card" or "close
  this card and all cards to its right" (disabled when the card is the
  rightmost). Closing several cards asks about unsaved drafts once across
  all of them; on mobile the cross keeps closing directly (#1032).
- Composing an email from a contact point no longer requires Gmail: a new
  per-user preference ("Compose email opens") picks between Gmail in the
  browser and the device's default mail app via `mailto:` — the automatic
  default uses Gmail only when the user's own Google account is connected.
  Email contact points additionally get a "compose with subject and text"
  popover that carries a prefilled subject and body into the draft; overlong
  mailto bodies fall back to the clipboard with a toast hint (#1027).
- Communication lists support batch editing like task lists: a multi-select
  toggle in the inbox card and the topic communications tab reveals per-row
  checkboxes and an action bar to assign the selected communications to a
  topic (additive) or delete them from miolimOS in one go (Gmail stays
  unchanged, with a confirmation prompt) (#1018).
- The card toolbar has a new `layers-plus` action that appends the card to the
  dashboard stack without navigating there — a toast confirms; the card shows
  up the next time the dashboard is opened. The action sits in every card
  head, not just the unified toolbar: list blades, settings pages and
  sub-pages, calendar, history, inbox, sources, time entries, tag lists,
  reference/render/properties blades and the tree-focus blade (#1005).
- Letters and outgoing invoices can be franked with a Deutsche Post
  Internetmarke printed straight into the DIN address field, so the letter
  goes into a window envelope with no separate stamp. A "Frankieren" block
  in the document blade buys the stamp via the Internetmarke REST API
  (per-user Portokasse/API credentials under Settings → Frankierung,
  secrets encrypted) or inserts a clearly marked dummy stamp for layout
  testing without an account (#995).
- Incoming invoices accept manually uploaded documents (PDF): an "upload
  document" button in the "Beleg" section attaches the original to invoices
  that were created manually instead of through the document import (#964).

### Changed

- The "duplicate card" icon in the card toolbar is now `copy-plus` instead of
  `copy`, so it is distinguishable from copy-to-clipboard actions (#1007).

### Fixed

- Buying a real Internetmarke no longer crashes after payment when the DHL
  API returns the voucher list as a plain array (one of its documented
  response shapes): the parser threw a TypeError and the paid voucher id was
  lost. Found by the new purchase-path tests, which now cover the login,
  both voucher response shapes, the wallet-empty error and the stamp
  download (#1055).
- Editing a task template no longer crashes with a 500: the edit link had
  been rendering an index view that was removed when settings moved into the
  blade stack (#613); editing now opens as a proper sub-blade (like users and
  agents), and validation failures redirect with an alert instead of hitting
  the missing view (#1054).
- Publishing a task draft with Ctrl+Shift+Enter while the title field still
  has focus no longer loses the freshly typed title: the publish request now
  carries the current title (like it already did for the description), and the
  server applies it before publishing (#1010).
- The tab row of a topic card no longer shows a vertical scrollbar: the active
  tab's underline overlap made the horizontally scrollable tab nav overflow by
  one pixel vertically; the separator line now lives on a wrapper so the tab
  links stay inside the scroll box (#998).
- The browser tab no longer reads "Wissen" when opening persons or organizations
  as a stack: the contacts list (sidebar "Personen" and the old `/contacts`
  redirect) titles the tab "Kontakte", and a person or organization opened as
  the first stack card titles it with its name (#982).
- On mobile, the horizontal card title bar (spine) keeps its content vertically
  centered: the footer buttons (history, close, draft pencil) no longer sit
  above the middle, and the bar grows with its content instead of pinning it to
  the top edge when the browser scales text (#950).
- Picking a task template no longer leaves its description invisibly stuck on
  the quick-add form: the selection now shows as a removable chip, and clearing
  the title (or removing the chip) discards the template description. Tasks
  typed without a template no longer silently carry the body of the last picked
  template (#966).
- Incoming invoices no longer offer time-entry assignment: the line blade hides
  the assigned/assignable times sections, the invoice card hides the time
  import, and the endpoints reject incoming invoices — billing own hours only
  applies to outgoing invoices (#968).
- VAT strings use a consistent section-sign notation with a non-breaking space
  ("§ 19 UStG" instead of "§19 UStG") in the German and English locales (#969,
  reported from immoOS).

## [0.3.2] - 2026-07-10

### Added

- Incoming invoices can be created manually from the invoice list — a third
  entry in the "new invoice" popover next to invoice/quote. The issuer picker
  offers all persons and organisations for incoming invoices (the issuer is an
  external party), instead of only own issuer companies (#946).
- Tasks show a backlinks section — knowledge items (notes, replies of other
  tasks) and other tasks whose description reference the task via a task
  wikilink. Task references are now recorded in the reference index; existing
  bodies were backfilled (#953).
- Task descriptions act as reference sources everywhere: their wikilinks to
  knowledge items appear in the backlinks panels and anchor popovers, and
  renaming a knowledge item rewrites title wikilinks in task descriptions too
  (#953).

### Changed

- Incoming invoices no longer carry a draft/final status or the PDF archiving
  lifecycle — no status field, no draft badge, no "archive current state". The
  artifact section is titled "Beleg" and holds the received original document
  (#946).

## [0.3.1] - 2026-07-09

### Added

- Person and organisation detail cards get a slim tab bar (master data ·
  communication) instead of one long vertical stack. The communication tab
  lists only the person's emails and appears only when there are any; the
  remaining backlinks (referencing items, tasks, awaitings) stay as a section
  in the master-data tab. People without linked data keep the flat layout
  (#849, adopted from immoos).

## [0.3.0] - 2026-07-09

### Added

- Invoices are a first-class entity with their own sidebar list, detail card
  and direction (outgoing/incoming). Outgoing invoices keep the number
  sequence and all rendering/e-invoice outputs; incoming invoices carry a due
  date, a payment status and the original PDF as a frozen artifact (#926,
  #934).
- Incoming-documents workflow: a new inbox processor analyses uploaded or
  mail-attached PDFs — ZUGFeRD/Factur-X e-invoices are read deterministically
  from the embedded EN 16931 XML (including payment terms), everything else is
  extracted by an LLM directly from the PDF with a schema-enforced JSON
  answer. A review step in the inbox card shows the extracted fields and
  selectable follow-up tasks before anything is persisted; deterministic
  e-invoices skip the review. Senders are matched via strong identifiers
  (VAT id, IBAN) before name matching and are created as organisation items
  with those identifiers when unknown (#934).
- Documents support `{{key}}` placeholders: values from the entity and its
  free info-block fields are merged into the body text before rendering;
  unresolved placeholders stay visible instead of silently disappearing, and
  the editor warns about them (#926).
- Scanned PDFs without a text layer get a searchable OCR copy on filing
  (requires the optional `ocrmypdf`/`tesseract-ocr-deu` packages; the step is
  skipped silently when they are missing) (#934).
- Documents without a mail context are matched against topics with the same
  embedding classifier used for e-mails; safe matches attach the topic
  automatically (#934).
- The dashboard shows a "task inbox" section for published tasks without a
  commitment (#930).
- Task spines show live status: WIP marker, done check, draft pencil and a
  focus highlight; list spines are unified and the collapse bar is easier to
  hit (#892, #893, #901, #902, #906, #913, #914, #919).
- Creating a document appends its card to the current stack instead of
  rebuilding a new one (#871).
- `simple_tabs` panels can persist the active tab across re-renders via an
  optional storage key (#915, adopted from the immoos fork).

### Changed

- The document model was split along "creation is a procedure, not an
  entity": `Document` now covers correspondence only (letter, NDA, SEPA
  mandate) while invoices/quotes live in the new `Invoice` entity. The shared
  machinery (parties, info-block fields, artifacts, lock, render/sign/archive)
  moved into a reusable printable layer that further entities can adopt
  (#926).
- Frozen PDF artifacts and free info-block fields are polymorphic and shared
  by all printable entities; the client portal lists artifacts of letters and
  invoices alike (#926).
- Persons and organisations no longer appear in a topic's knowledge list
  (#932).

### Fixed

- NDA PDFs lost their page margins because Chrome now prefers the theme's
  `@page { margin: 0 }` rule over print-call margins; the NDA layout sets its
  own `@page` override (#926).
- The sidebar collapse hid labels on mobile although the rail is
  desktop-only; collapse hiding is now guarded by the `md:` breakpoint
  (#856, adopted from the immoos fork).
- Newly created users received no default capabilities and hit
  "not allowed to read Task" on first login (#927, adopted from the immoos
  fork).
- Sender matching tolerates grouped IBANs ("DE89 3704 …") in master data, and
  the invoice number sequence ignores incoming invoices (#941).

### ⚠️ Upgrade notes

- The migration **deletes legacy invoice/quote documents** (`Document` rows of
  kind `rechnung`/`angebot` and their positions) instead of migrating them —
  they predate the new `Invoice` entity. Letters, NDAs and SEPA mandates are
  untouched.
- LLM extraction of incoming documents requires an Anthropic API key
  (`ANTHROPIC_API_KEY` or credentials); without it, only ZUGFeRD e-invoices
  are processed automatically.
- For OCR text layers install the optional packages:
  `apt install ocrmypdf tesseract-ocr-deu`.

## [0.2.1] - 2026-07-07

### Added

- A shared card toolbar gives every entity card the same connecting bar: the
  generic card actions (duplicate, reload, focus, close) live in one partial,
  and each card supplies its own entity-specific actions through a slot
  (#861, #868).
- Document cards carry their output actions (preview, PDF, ZUGFeRD, XRechnung,
  signed PDF, delete) as icons in the card toolbar instead of a text footer,
  with new Lucide-style icons for PDF, ZUGFeRD and the signed PDF plus an "XML"
  badge for XRechnung (#868).
- Pressing Tab in a task title now jumps straight into the description editor
  instead of stepping through the intervening controls (#867).
- A "close card" action is available at the right end of the card toolbar, in
  addition to the one on the spine (#861).

### Changed

- The publish/send action uses a paper-plane (send) icon instead of a globe
  across tasks, replies and knowledge items; the globe stays only for genuine
  web actions, and "complete contact data from a URL" now uses a user-search
  icon (#857, #858).
- Card toolbar icons are grouped consistently: entity actions on the left, card
  actions (duplicate/reload/focus/close) on the right (#863).
- The "revert to draft" icon is a neutral outline instead of a filled amber
  accent (#862).
- Sidebar: the scrollable area ends just above the bottom edge so the browser's
  native link preview can no longer cover an entry, the scrollbar is confined to
  the scrollable section, and the header, pinned items and settings entry stay
  fixed (#860, #875).
- The frame around the blade stack is half as wide (#877).
- The mobile top bar is decluttered — the timer and secondary icons are hidden
  on small screens (#857).

### Fixed

- Sidebar entries no longer shift vertically when the collapsed sidebar is
  expanded on hover, and all icons stay aligned on one vertical line (#859).
- Clicking into a text field of a partially visible stack card now scrolls the
  card fully into view, matching a click elsewhere in the card (#864).
- An invoice with no issuer selected no longer prints "miolim" in the
  letterhead; the header stays empty (#874).

## [0.2.0] - 2026-07-06

### Added

- First-run setup screen (#806): a fresh instance asks for the admin
  account in the browser instead of requiring `db:seed` + environment
  variables; `db:seed` now only loads optional example data.
- The stack history drawer (incl. pinned stacks) now syncs across devices:
  compositions live on the server per user, merged by final composition;
  localStorage remains a fast cache and offline fallback (#816).
- Configurable sidebar layout in the preferences (#846): the sidebar
  sections can be reordered and toggled per user, and the layout editor
  shows each section's icon.
- Person status is now shown on the main person icon (via its shape and
  colour) with a click menu to change it directly (#840).

### Changed

- Topic statuses reduced from four to two - active/inactive - since the
  three non-active statuses behaved identically; the topics list gains a
  "show inactive" filter and the topic type-ahead marks inactive topics
  while keeping them findable (#817). Migration maps old statuses to
  inactive.
- Generalization for self-hosters (#806): the research agent is
  configurable via `MIOLIMOS_RESEARCHER_EMAIL`, maintenance rake tasks use
  the instance's first human actor, Crossref/OpenLibrary user agents
  reference the project URL, and the default capability matrix lives in
  one place (`CapabilityDefaults`).
- Dependency refresh (first Dependabot batch, #805): puma 8.0.2,
  tailwindcss-rails 4.6, rubyzip 3.4.1, signet 0.22, google-apis gems,
  jbuilder 2.15.1, brakeman 8.0.5, thruster 0.1.22; GitHub Actions bumped
  (checkout v7, setup-node v6, docker actions). image_processing 2.0 no
  longer bundles a backend — `ruby-vips` is now declared explicitly.
- Popover menus can now be left-aligned and are clamped to the viewport so
  they no longer overflow the screen edge (#840).
- The dashboard icon changed from a house to a gauge (#843).

### Fixed

- A double-submit on the first-run setup no longer shows a 422 error page -
  the stale-token request now redirects to the login (#818).
- History view tracking now counts only the focused (active) stack card -
  previously every open card accumulated view time simultaneously, and even
  cleaning up a stack created history entries (#816). The first-ping retry
  after tab switches now actually happens.
- Agent pokes now send a safety Enter so prompts do not sit unsubmitted in
  the agent terminal when the first Enter lands mid-render (#815).
- Status messages from redirect flows ("topic created", ...) now appear as
  auto-dismissing toasts instead of static banners that never disappeared -
  especially noticeable on mobile (#809).
- Entity links inside stack cards now consistently open in the current
  stack instead of navigating away (#810): person-card backlinks (emails,
  awaitings), task chips (sources, knowledge, contacts), awaiting detail
  links (contact, task, triggering email), tasks-from-email links, and the
  topic marker on task rows.
- The accounts table now stays inside its card - the Google-Calendar target
  field no longer overflows it (#802).
- Adding or editing a person now expands a collapsed person section instead
  of appearing to do nothing (#845).
- Creating a person no longer flickers the form fields, and title/name
  handling is automatic (#827).

## [0.1.0] - 2026-07-03

First versioned, public baseline of miolimOS — the repository went public with
this release (fresh-start history; prior development lived in a private repo).

### Added

- Tasks, knowledge (Markdown notes with `[[wikilinks]]`), people &
  organizations, sources/citations, communications, time tracking,
  documents/invoices and a customer portal, in a stackable cards-in-a-stack UI.
- Bilingual (German/English) interface.
- Token-authenticated Operations API and optional autonomous agents.
- Optional integrations (Ollama email classification, Anthropic/OpenAI LLMs,
  Google Gmail/Calendar, audio/video transcription incl. speaker diarization,
  e-invoices, off-site backup) that all degrade gracefully when not configured.
- Version & release management: a `VERSION` file as the single source of truth,
  `Miolimos::VERSION` exposed in code, the version shown in the Settings footer,
  this changelog, an upgrade guide, and a documented release process (#745).
- Test coverage for previously untested live paths: task/knowledge replies,
  communication tags, settings templates, stack history resolve, and the
  Gmail send path (#801).
- JavaScript unit tests (`node --test test/javascript/*.test.js`, no build
  step) for the blade-stack routing table and history persistence; JS tests
  and the Cuprite system tests now run as separate CI jobs (#801).

### Changed

- Contact enrichment from a URL (#761) extracted from the controller into the
  `ContactEnrichment` service; behaviour unchanged (#801).
- Size refactorings, behaviour unchanged (#803): topic tab-list loading moved
  into the `TopicListLoading` concern; the wikilink resolver split into
  per-phase helpers; the knowledge-item detail view cut into section partials;
  edit-mode, mobile-layout and card-resize logic extracted from
  `blade_stack_controller.js` into lib mixins.

### Fixed

- Two Ruby deprecation warnings: a frozen-string mutation in the wikilink
  renderer and a `JSON.generate` encoding warning (binary Gmail bodies) that
  would raise with json 3.0 (#801).

[Unreleased]: https://github.com/miolim/miolimos/compare/v0.8.2...HEAD
[0.8.2]: https://github.com/miolim/miolimos/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/miolim/miolimos/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/miolim/miolimos/compare/v0.7.1...v0.8.0
[0.7.1]: https://github.com/miolim/miolimos/compare/v0.7.0...v0.7.1
[0.7.0]: https://github.com/miolim/miolimos/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/miolim/miolimos/compare/v0.5.2...v0.6.0
[0.5.2]: https://github.com/miolim/miolimos/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/miolim/miolimos/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/miolim/miolimos/compare/v0.4.2...v0.5.0
[0.4.2]: https://github.com/miolim/miolimos/compare/v0.4.1...v0.4.2
[0.4.1]: https://github.com/miolim/miolimos/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/miolim/miolimos/compare/v0.3.5...v0.4.0
[0.3.5]: https://github.com/miolim/miolimos/compare/v0.3.4...v0.3.5
[0.3.4]: https://github.com/miolim/miolimos/compare/v0.3.3...v0.3.4
[0.3.3]: https://github.com/miolim/miolimos/compare/v0.3.2...v0.3.3
[0.3.2]: https://github.com/miolim/miolimos/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/miolim/miolimos/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/miolim/miolimos/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/miolim/miolimos/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/miolim/miolimos/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/miolim/miolimos/releases/tag/v0.1.0
