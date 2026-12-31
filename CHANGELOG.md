# Changelog

All notable changes to codewars.nvim are documented here.

## [Unreleased]

### Changed
- Signing in, signing out or submitting a kata no longer fixes the language
  the kata list and `:CW next` start with. They read your default language
  when one of them first needs it, so a change to it before then now applies
  to them: the language that sign-in detects (unless `:CW lang default`
  saved one, which sign-in leaves alone) or one that `:CW lang default`
  sets. It does not if something else that uses the picker, such as
  `:CW unfinished`, ran first.
- The kata list's checkmark now follows the language the list is judging by:
  its language filter, or your default language while it shows all
  languages. Codewars counts completion per language, so a kata solved in
  Python is still unsolved in Rust, but the list marked it done in every
  language. Now only a kata solved in that language gets the bright
  checkmark (`codewars_completed`). A kata solved only in other languages,
  or a kata the completed list names no language for, gets an outlined
  check in grey instead (icon `completed_other`, highlight group
  `codewars_completed_other`; set them in `icons` and `theme` like the
  others). The outline is a different shape, so the two marks also differ in
  vim.ui.select (`picker.provider = "select"`, or unset without telescope
  installed), which gets plain text.
- `:CW next` now skips only the kata you have solved in the language it is
  about to open, plus the ones you already have open. It skipped a kata
  solved in any language, so one you had finished in Python was passed over
  by `:CW next rust` too. A kata solved only in other languages, or a kata
  the completed list names no language for, is no longer skipped for that;
  the language, kyu and open-kata rules still apply to it.

## [0.5.0] - 2026-12-20

### Added
- `storage.path`: a function that decides where each solution file goes,
  given the kata's language, slug and extension, as a path inside
  `storage.home`. Use it to file solutions into per-language folders of a
  repository. Unset, files stay `<slug>.<ext>` flat in `storage.home`.
  The path must end in the language's extension. A kata opened before keeps
  its flat file. `:CW unfinished` lists such a file by the slug now kept in
  `.seeded.json`.

### Fixed
- A request that Codewars answers with a redirect no longer fails with
  "E5560: Vimscript function "tempname" must not be called in a fast event
  context" and leaves its caller waiting for a reply forever. The next hop
  is now sent from the main loop.

## [0.4.1] - 2026-12-13

### Security
- The session cookie and the runner token no longer appear on curl's command
  line, where any user on the same machine could read them with `ps`. They
  are passed in a private temporary file (`-H @file`), which needs curl
  7.55.0 or newer.
- Redirects are now followed by the plugin instead of by curl, and only when
  they stay on the same site over HTTPS. A redirect to anywhere else is
  refused with an error, so the CSRF token (and, on curl older than 7.83, the
  session cookie) can no longer be sent on to another host.
- Ids, slugs, languages and usernames are checked before they are put into
  a request path. A value with `/`, `..`, `?` or a space in it, which could
  point the request at a different Codewars endpoint, now stops the request
  with an error. curl's `[]`/`{}` URL patterns are turned off (`-g`).
- With `debug = true`, logged responses no longer show session cookies
  (`Set-Cookie`), CSRF tokens or runner tokens; they read `[hidden]`.
- Modelines in solution files are no longer read. A solution file starts as
  code from the kata's author, and a modeline in it could change your editor
  options. If you use modelines in your own solutions, set `modeline = true`.

### Fixed
- A kata whose Codewars slug holds a character a file name can't, such as
  "USD => CNY" (`usd-equals->-cny`), opens again from the kata list,
  `:CW completed`, `:CW unfinished` and `:CW recent` instead of failing with
  "Invalid kata slug". It goes by its id: its solution file is `<id>.<ext>`.
  `:CW train` by its title, or by a URL with its slug, can't find it; use its
  id or a URL with the id (`codewars.com/kata/<id>`). If you started such a
  kata on 0.3.x, its file is named after the slug (say `usd-equals->-cny.py`)
  and is not opened; copy its code into `<id>.<ext>`.

## [0.4.0] - 2026-12-06

### Added
- `theme` overrides accept `link = "Group"` to take a group's color from your
  colorscheme, from #35: `theme = { codewars_breadcrumb = { link = "Comment" } }`.
  A link on its own replaces the default for that group instead of being
  merged into it. With style keys alongside, `{ link = "Title", bold = true }`
  gives that group's foreground color plus the styles, since a link cannot
  carry styles. The default colors are unchanged.
- The kata list keeps itself current without rebuilding. Once a day, in the
  background, it reads Codewars' "Newest" listing and merges in kata that
  are new or whose name, rank or languages changed, stopping at the first
  page with nothing new — usually one or two requests instead of the ~290
  of a full build. The full rebuild every `cache.update_interval` remains
  as a safety net. `cache.check_interval` sets how often it looks.
- `:CW unfinished` lists the kata you started and never submitted, most
  recently changed first, and opens the one you pick in the language you were
  writing it in, in the very file you picked: a kata with an older `<id>.py`
  and a `<slug>.py` is two rows, and each opens its own. A kata is open in
  one tab per language, so if the other file is already open there you land
  on that tab and a warning names both files; close the open one to open the
  other. A kata counts once its solution file no longer holds the starter it
  was seeded with — one you only opened is left out. Indentation, trailing
  spaces, blank lines and the final newline do not count as work on it;
  anything else does, down to a space inside a string. A kata completed in
  that language is left out too. A solution that is a symlink counts like
  any other, by the file it points at. To know the starter, the plugin now
  records a fingerprint of it in `.seeded.json` beside your solutions
  whenever it seeds one, resets one or toggles a template on an untouched
  one. A reset adds the new starter and keeps the earlier ones, since the
  file on disk holds what it held until you save, and an untouched file must not turn up
  in the list because you reset and then discarded the buffer. Files from
  before that cannot be checked yet: they are listed, marked
  `not checked`, until you next open the kata. Rows read like the kata
  list's: rank in its colour, the kata's name, its language and how long ago
  you last changed it. A kata the cached catalogue does not hold is named
  from when you last opened it, then from `:CW recent`, or looked up as
  `:CW completed` does, in the background so the picker opens at once and
  fills the rest in. Kata details cached before names were kept have a rank
  and no name; those are looked up again for this list too. Names past the
  first 50 keep filling in while the picker is open, one request about every
  second to stay under Codewars' rate limit and waiting out a refusal before
  asking again; the `vim.ui.select` list cannot redraw, so those show the
  next time it opens.
- `indent` option: one indentation style per language, set in `setup()` the
  way templates are — `indent = { python = 4, c = 4, go = "tabs" }`. Codewars'
  starter code is not consistently indented; the same language arrives with
  two spaces on one kata and four on the next. For a language you list, the
  starter is converted as it is seeded (new kata, `:CW reset`, language
  switch) and the solution buffer's indent options are set to match, after
  any ftplugin. A starter whose indentation cannot be read with certainty is
  left as it came, solution files already on disk are never rewritten, and a
  language you leave out is not touched at all.
- `:CW next [lang] [kyu]` opens the next unsolved kata matching the filters
  you last chose in the list menus — your language, rank and sort — without
  opening the picker. Either argument overrides for that call, in either
  order: `:CW next 6`, `:CW next rust`, `:CW next rust 6`, `:CW next 8,7`.
  Run from inside a kata, it stays in that kata's language unless you name
  another, and it never serves a kata you have solved or already have open,
  so running it again from one you would rather skip moves on. With the list sorted easiest-first it walks a rank in order; with
  shuffle it picks at random within the slice. `focus` remains Codewars' curated queue;
  this is your own slice of the catalogue. A successful submit now ends with
  `:CW next for another.`
- telescope.nvim is now optional. Without it every picker goes through
  `vim.ui.select`, so the kata list, kumite browser and language menus open in
  whatever picker you registered globally (fzf-lua, snacks.picker, dressing,
  telescope-ui-select). The kata list's sort / language / difficulty / reset
  and the kumite browser's paging and language become rows of the list in
  place of the telescope-only keys. Set `picker = { provider = "telescope" }`
  or `"select"` to choose; unset, telescope is used when it is installed.
- `:CW recent` (also Menu > Katas > Reopen Last Kata, `r`) takes you straight
  back into the kata you opened last, in the language you last used; one that
  is still open in a tab is brought forward. Opens are recorded locally (last
  50, per kata and language). `:CW recent <lang>` reopens it in another
  language instead, without changing your default language.

### Changed
- The dashboard's Exit is now `q` instead of `qa`, matching the default key
  that closes popups. `qa` made Neovim wait `timeoutlen` after `q`; pausing
  longer than that ran the built-in `q`, so the `a` started recording a macro
  instead of exiting.
- `:CW submit` right after a passing `:CW attempt` now waits for Codewars to
  register the attempt and then submits on its own, instead of refusing with
  "Still registering your last attempt — try :CW submit again in a moment".
  The attempt's results appear before that registration has finished, so a
  quick submit used to land inside the window and the console sat on
  "Submitting..." while you guessed when to retry. If the registration fails,
  or another run has started by the time it lands, nothing is submitted and
  you are told why.
- `theme` overrides now ignore the `default` and `force` keys, with a warning
  naming the group. They used to be passed on to Neovim, where `default` kept
  whatever definition a group already had, so an override could silently not
  apply, and a link to such a group could show another color than the group
  itself. An override now always applies.
- `:CW completed` lists your most recently completed kata first. A new
  "Recently completed" sort does this; the Sort menu still switches to the
  others. Only the completed list offers it, since the kata list's kata carry
  no completion date, and it is not remembered for `:CW list` or `:CW next`.
- The dashboard header no longer waits on a network round trip to show who you
  are. Your username, rank, honor and completed count are remembered between
  launches, so the menu paints them immediately instead of sitting on a bare
  "Signed in" first. Discovering the username meant fetching the Codewars
  dashboard — a large, per-user HTML page whose response time ranged from
  under a second to fifteen — and nothing could be drawn until it answered.
  That request still runs, but in the background, and only to confirm the
  cached identity, refresh your auto-detected language and notice an expired
  session.

### Security
- The saved session cookie is now readable and writable only by you (0600).
  It is written to a new private file and renamed into place, so a failed
  save never leaves a readable copy behind or destroys the session you had.
  An older world-readable cookie is replaced the next time you sign in; run
  `chmod 600 ~/.cache/nvim/codewars/cookie` to fix yours right away.
- The unsaved-draft stash refuses any id that is not a Codewars id (24 hex
  characters) or a new kumite draft's `local-<digits>` id, so a malformed
  server reply can no longer make a dirty close write outside the cache
  directory. When a stash is refused, every buffer (code, fixture, kata
  panes) is kept as a rescued buffer that `:write` really saves and that
  Vim will not drop without `:bd!`.
- `:CW open` refuses a kata whose slug holds anything but letters, digits,
  `-` and `_`, on every platform, and its fallback for Neovim older than 0.10
  passes the URL as an argument instead of through the shell.

### Fixed
- `:CW open` on a Neovim older than 0.10 no longer treats FreeBSD, OpenBSD,
  NetBSD and other Unix systems as Windows: only Windows uses `cmd.exe`,
  macOS uses `open`, and everything else uses `xdg-open`. If that opener is
  not installed, nothing is started and the message names it and gives the
  kata URL so you can open it yourself.
- A kata slug, or a solution file picked from `:CW unfinished`, is no longer
  trusted to be a file name. A slug that Codewars sent or that was typed,
  holding a `/`, `..` or any character but ASCII letters, digits, `_` and
  `-`, could have created or opened a file outside your solutions directory,
  and written a session cache file outside the cache's own folder; the same
  went for a picked file name, a language name, and a kata id used to find an
  older `<id>.py`. A value that was passed but is empty or of the wrong type,
  such as `false`, now counts as invalid rather than as not given. The kata
  now does not open: nothing is created and an error names the slug, language
  or file name. A file named after a kata's id is only looked up when the id
  is exactly 24 hexadecimal characters.
- A language switch that fails and is rolled back no longer puts the language
  it failed to switch to at the top of `:CW recent`; the history is recorded
  once the switch has gone through, so it says what the kata is open in.
- Submitting a kata you had already solved in another language now records
  the new language as completed straight away. Only a kata missing from the
  completed cache was recorded, so the solution you had just submitted kept
  showing in `:CW unfinished` (and `:CW focus` could still treat the kata as
  unsolved in that language) until the next successful refresh. A refresh
  already under way when you submit no longer undoes it either: the language
  stays until Codewars' own list includes it, and the completed list now
  refreshes one request at a time: asking for it again while a refresh is
  running waits for that one instead of starting another. A refresh that
  lands after you signed in as someone else, or after the cache was cleared
  by a cookie change, is dropped rather than written over the cache that is
  there now. Looking up kata details (the names and ranks in `:CW completed`
  and `:CW unfinished`) follows the same rule, and adds what it found to the
  cache as it is when it finishes instead of writing back what it read when
  it started, so two lookups running at once no longer erase each other's
  names. `:CW unfinished` with no completed list to judge by says so instead
  of listing the kata you have solved: when fetching the list failed, and
  when it does not know who you are yet. Your username is only detected when
  `:CW menu` opens, so run first it now detects it the way the menu does; with
  no cookie saved, or one Codewars no longer accepts, it asks you to sign in
  with `:CW cookie`. A completed list that was ever fetched in full is used as
  it is, stale or with no kata in it, signed in or not; the kata a submit
  marks before any list was fetched are not a list, so it fetches first. If
  the cache directory cannot be written (read-only, or full), the list that
  was fetched is still the one used and a warning says it could not be
  saved, instead of reading back what was on disk; the same for the kata
  names looked up, which stay in memory for the open picker, with one
  warning for the whole lookup, and are written once a write lands.
- Math written in a ```` ``$…$`` ```` or ```` ```$…$``` ```` code span now renders, instead of the rest of the description being shown as raw code.
- A kata description with one tag nested inside another of the same name,
  such as a blockquote in a blockquote, no longer leaves broken markup behind.
  The converter ended the outer tag at the first closing tag it met; it now
  pairs each closing tag with its own opener, so nested quotes render as `>`
  and `> >` and nested list items are all kept. A tag with no partner is left
  as written, and so is nesting more than 64 levels deep. Malformed markup
  renders in time proportional to its length: tens of thousands of nested or
  unfinished tags (`<b ` with no `>`, for one) no longer stall the render for
  seconds (#30).
- The solutions popup no longer runs off the screen on a very short editor.
  When there is no room for both panes it drops the info box (or the
  comments pane) and keeps the code, and it never starts above the top row.
  On an editor too short for even one pane it says so instead of opening,
  and `c` says when the comments do not fit. Resizing the terminal while the
  popup is open lays it out again for the new size instead of leaving it
  where it was, keeping your solution, cursor and focused pane (#29).
- `:colorscheme` no longer wipes the codewars colors, from #35. Switching
  colorscheme clears every highlight group, and the plugin only set its own
  once at startup, so the header, ranks and language icons lost their colors
  until you restarted Neovim. They are now set again after every colorscheme
  change, with your `theme` overrides applied.
- After `:CW kumite unpublish` or `:CW kumite convert` turns a published
  kumite back into a draft, `i`/`a`/`o` and `q` work again instead of still
  warning that it is read-only. Your own buffer-local mappings of those keys
  are left alone.
- Signing in as a different account while `:CW focus` or `:CW focus skip` is
  fetching no longer lets that fetch carry on under the new account (it could
  pop the new account's queue) or become the remembered focus.
- The kata editor now locks while an unpublish or delete is in flight, as it
  already did for a save or publish, so a save can no longer cross an
  unpublish and leave the editor showing Published for a kata that is a
  draft. Other open editors of the same kata get the result too; after a
  delete they stay open, read-only and marked Deleted, so unsaved text is
  not lost. An editor that finishes opening after the reply arrives still
  shows the state it loaded with until you reopen it.
- Kata names in the list no longer show HTML codes: `Python&#39;s` now reads
  `Python's`, `&amp;` reads `&`. A list cached before this keeps the old
  names until its next full rebuild; the daily check corrects the ones it
  sees sooner.
- Signing in again with `:CW cookie` now puts your name back in the dashboard
  header. Saving the cookie cleared the detected username, but only the
  dashboard's own Cookie > Update button looked it up again, so the command
  the "Session expired" header points you to left a nameless grey
  `Signed in` until Neovim restarted. Any cookie change now reaches the
  dashboard, whichever command made it: a sign-in looks the account up
  (once — the button no longer scrapes the dashboard a second time) and
  drops the previous session's stats, and a sign-out, `:CW cookie delete`
  included, returns it to the Sign In page.
- Signing out while the dashboard said "Session expired" really signs out.
  The deleted cookie was read back and kept in memory, and sent with every
  request for the rest of the session.
- A cookie Codewars refuses now reads `Session expired` instead of
  `Signed in`. Only the check against a cached profile could say so, and
  there is never one right after a sign-in.
- A language switch that failed part-way no longer forgets that the previous
  language's attempt was still being registered, which let `:CW submit` go
  out before Codewars had counted the attempt.
- `:CW list` no longer fetches the whole kata catalogue every time it opens.
  Codewars answers `429 Too Many Requests` once about 60 search pages land
  inside a minute, and the build ran at about three a second. Every attempt
  hit the limit around 1,500 kata in, threw the run away and cached nothing,
  so the next open started over and hit the same wall. The build now stays
  under the limit (one page every ~1.1s; about five minutes for the
  ~8,500-kata catalogue, once). If it is refused anyway, it pauses and asks
  for the same page again instead of giving up.
- An interrupted list build resumes where it stopped. Each finished rank is
  saved to `problemlist.partial.json`, so a later `:CW list` or
  `:CW cache update` fetches only the ranks that are still missing. The
  checkpoint is removed once the complete list is written, and
  `problemlist.json` still only ever holds a complete list.
- Opening the list again while it is still being built no longer starts a
  second build alongside the first. It reports progress, and the picker
  opens once, when the build finishes. Search pages also time out after 30s,
  so a request that never answers cannot stall the build.
- The dashboard now says when your session has expired. It used to paint
  your name, rank and honor from the cache as if you were signed in — the
  stats are public, so the cache refreshes with no session at all — and then
  warn on every launch that it could not confirm your account. The header
  now reads `Session expired — :CW cookie` and the stats row stays blank
  until the session is confirmed again or a new cookie is set. A rate limit
  or dropped connection still warns rather than being mistaken for expiry.
- Reloading the plugin in a live session no longer strands your open katas.
  `_Cw_state` survives a `package.loaded` clear, so a reload keeps its handles
  on every mounted kata and menu instead of leaking their buffers and windows.
- Calling `setup()` a second time replaces the standalone-dashboard `VimEnter`
  hook rather than stacking another copy alongside it.
- The preserved state is merged rather than adopted whole, so a table written
  by an older version arrives with every field this one needs instead of
  erroring on the first `:CW` after the reload.
- The dashboard's completed count keeps updating after a reload; it used to
  stop for the rest of the session, silently.
- The menu no longer jumps as the stats arrive: the row is reserved from the
  first draw rather than appearing and pushing the block down.
- A cache write that fails partway now keeps the previous cache; the file
  itself, with its owner, permissions and read-only state, is never swapped out.
  A cache that cannot be backed up first, because the directory cannot be
  written or the disk is full, is left as it is and the write is reported as
  failed, not done without a backup. A cache you deleted is never brought back
  from a backup left beside it. This guards against failed writes and
  crashes, and assumes the cache directory is yours: anyone who can write there
  can already change your caches.
- A rate limit that says when to retry as a date (`Retry-After: Wed, 21 Oct
  2026 07:28:00 GMT`) is now honoured like one that says it in seconds,
  instead of always waiting the longest backoff. The two obsolete date forms
  are read too (#26).
- A search page whose results Codewars marked up a little differently is no
  longer dropped without a word. Kata links with more attributes, single
  quotes, a trailing query or a title wrapped in a tag are read; a "Train"
  button is never taken for the title. Each result is read from its own
  element and no further, so a link in a footer after the last one is never
  taken for its title, and its language list is no longer cut short; a result
  with no closing tag counts as dropped. Only real tags count: text that
  merely looks like one, in a comment, a script, a style, a textarea, a title,
  a template, `xmp`, `iframe`, `noembed`, `noframes`, `noscript`, after a
  `plaintext` or in a quoted attribute value, neither makes a result nor
  changes where one ends, and a result is the element with `list-item-kata`
  as a whole class name. A result's link and languages are read from the
  parsed attributes of its tags, with character references decoded, so a
  link written `href="&#47;kata&#47;..."` is read, and a `>` or an `href=`
  inside another attribute's value cannot hide a title or stand in for one.
  The reader is for Codewars' search markup, not a general HTML parser:
  what it cannot read is dropped or, for a whole page, drift. A
  page with results that all fail to
  read now stops the kata list build (the cache is left as it was) and the
  daily check with a warning that the markup may have changed, instead of
  passing for the end of a rank. When only some are dropped, the rest are
  kept and one warning says how many, counting those dropped before a build
  was cut short and resumed; the daily check then reads on past that page and
  looks again at the next open (#27).

## [0.3.4] - 2026-08-29

### Changed
- `:CW cookie` asks for the two values one box at a time — the `CSRF-TOKEN`
  value, then the `_session_id` value — instead of making you splice them
  into a single `CSRF-TOKEN=...; _session_id=...` header. Each box trims a
  pasted cookie name, a trailing `;` and surrounding whitespace, so copying a
  whole row out of the DevTools cookie table works. Pasting the full header
  into the first box still works and skips the second.
- A solution template carrying more than one `{{starter}}` now warns once per
  language. It renders — your code goes in the last one — but `:CW template
  off` cannot tell which is yours, so it would refuse a buffer that opened
  without complaint.

### Fixed
- Opening a kata puts the cursor on your starter code instead of at the top of
  your template. It follows the starter wherever the template puts it, so a
  template with a main guard or helpers after `{{starter}}` no longer lands you
  in its own suffix, and one like `return {{starter}};` leaves you on your last
  character rather than its semicolon. A position restored from a previous
  visit is kept when it is inside your code and overridden when it is in the
  template's boilerplate.
- `:CW reset` moves the cursor to the starter, rather than leaving it wherever
  it was before the buffer was rewritten.
## [0.3.3] - 2026-08-26

### Added
- Math in kata descriptions is rendered as readable text instead of raw
  LaTeX. `$…$`, `$$…$$` and ```` ```math ```` blocks (what Codewars typesets
  with KaTeX) are translated: `\frac{x_A + x_B + x_C}{3}` → `(x_A + x_B + x_C)/3`,
  `x^2` → `x²`, `a_{i+1}` → `aᵢ₊₁`, `\sqrt{n}` → `√n`, Greek letters,
  `\le \ne \cdot \times \sum \infty \in \to …` → `≤ ≠ · × ∑ ∞ ∈ →`,
  `\mathbb{N}` → `ℕ`, and `\\` starts a new line. Inline math becomes a code
  span and block math a fenced block, so markdown never mangles it; anything
  the translator does not know is kept as written. A `$` inside code, or a
  price like `$5`, is left alone.

### Changed
- The problem list no longer expires under you. It is trusted for 30 days
  (was 7), and even past that `:CW list` and `:CW random` open the list you
  have immediately and rebuild it in the background — the minutes-long,
  rate-limit-prone rebuild never blocks you again unless nothing is cached
  at all. `:CW doctor` shows the list's age. The completed-kata list keeps
  its own one-day refresh (`cache.completed_interval`) so kata you solve on
  the website still show as completed promptly; if you had set
  `cache.update_interval` to shorten that, move the value to the new option.

### Fixed
- Math that an author wrote inside a code span (`` `$\text{Min} = \dfrac{\text{Age}}{2} + 7$` ``,
  which Codewars renders too) is now translated like bare `$…$`; a code span
  that is not entirely a formula (`` `$HOME` ``) is still left as code.
- `:CW list difficulty=` and `order=` behave like the picker's own menus.
  `<Tab>` after `difficulty=` or `order=` completes the value without erasing
  what you typed (`difficulty=8,` offers `difficulty=8,7`, …). `difficulty=`
  is applied as the picker's own rank filter — one rank or a set — so
  `Ctrl-d` shows it selected with the real per-rank counts instead of "All
  ranks" and zeros, and can widen back to all ranks; a plain `:CW list`
  keeps whatever you last chose in the menus. `order=` was silently ignored
  for the cached list and accepted values it could never honour (the cached
  catalogue has no dates, and "popularity" would only have reproduced
  easiest-first); it now selects the picker's sort mode — `shuffle`, `name`,
  `satisfaction`, `hardest`, `easiest` — and rejects anything else, including
  an empty or doubled value. `Ctrl-s` offers the same five, and both they and
  the rank counts work in `:CW completed` too.
- `:CW train "remove first and last character"` works: the `:CW` command was
  registered with `-bar`, under which a double quote starts an Ex comment, so
  everything from the quote on was thrown away before the plugin saw it.
  `:CW` can no longer be chained with `|`; quote a title instead.
- Smaller fixes across the UI: the kata list's "language unavailable" warning
  judges each kata against the language you are filtering by, not the default;
  kumite ages in the list are computed in UTC (they were off by your timezone);
  a runner reply arriving after the console was closed is ignored instead of
  raising; a passing result with an empty `reason` no longer shows an empty
  "Error" section; a confirmation prompt containing a token wider than the box
  (a URL) is wrapped instead of overflowing; `:CW` no longer errors when the
  remembered menu buffer is gone but its window is not; and closing a kata no
  longer leaves a stray scratch buffer behind.
- `:CW doctor` checks more of what the parsers return: the kumite-list check
  now verifies id, author, language and pagination, and the kata-edit check
  verifies the test fixture is extracted.
- `:CW submit` is only unlocked by a real `:CW attempt`. A passing `:CW test`
  runs against the editable test-cases pane, so it no longer counts; submit
  waits until Codewars has registered the attempt instead of finalizing a
  moment too early; and an attempt whose reply arrives after you switched
  language is credited to the session it ran on, not the new one. If a
  language switch fails half-way, every session field (ids, fixtures,
  file) is put back and the previous buffer is shown again, instead of
  leaving a mix of the old buffer and the new session.
- `:CW train` accepts a kata title the way COMMANDS.md always said it did:
  `:CW train Unique In Order python` and `:CW train "Unique In Order"` both
  work (a trailing word that names a language is the language; quotes keep a
  title together), and an unknown language after a slug is reported as
  `Unknown language: …` instead of an assertion from deep inside the kata
  path. `:CW list difficulty=abc` reports the bad value instead of raising.
- Solution comments keep generics: `List<string>`, `Map<K, V>` and
  `ArrayList<>` used to be stripped as if they were HTML tags. Numeric HTML
  entities (`&#8217;`, `&#xA9;`) in clan names and comments are decoded.
  One-line community solutions of ten characters or fewer are no longer
  dropped from the solutions list.
- A kata description whose `<pre>` block contains inline code no longer shows
  a literal `CWMD1` placeholder where the code should be.
- Reading your profile from the dashboard no longer fails on accounts whose
  data contains an escaped quote before a closing parenthesis.
- The completed-kata cache can no longer be quietly wrong. Solving a kata
  while the cache is missing or expired records it without stamping a
  one-item list as a complete, fresh cache; a refresh that gets a reply it
  does not understand keeps the cached list (and says so) instead of
  overwriting it with an empty one; a kata you solved while a background
  refresh was running stays marked complete; a refresh that fails passes the
  error to the caller rather than pretending you have no completed kata; and
  the "Fetched N kata details" message counts only the ones that worked,
  with a rate-limit hint when that is why some failed. The problem-list
  cache is left untouched when every search page comes back empty (site
  markup drift), instead of being replaced by an empty fresh cache.
- Solution templates round-trip exactly. A function template that builds
  its text from `ctx.starter` is now recognised by `:CW template on/off`
  (it used to be reported as having no `{{starter}}`); blank lines at the end
  of your code survive `on` → `off`; whitespace-only lines come back with
  their spaces; and a template that is nothing but `{{starter}}` never claims
  to match a buffer, so `:CW template off` cannot cut lines from it.
- The seeded NASM kumite fixture compiles: it is a C (criterion) file and now
  starts with a C comment instead of a NASM `;` comment.
- `lang = false` in `setup()` is treated as "not set" instead of becoming the
  default language; a kata whose API reply carries `testLanguage = ""` gets
  the test pane's proper filetype (NASM/SQL/etc. map to their test language).
- Kumite editing follows its state machine everywhere. Buffers lock while a
  save or publish is in flight and unlock again afterwards; `:CW kumite run`
  refuses to run mid-save; `:CW kumite convert` refuses someone else's kumite
  (fork it first) and refuses while you have unsaved edits, so the kata is built
  from what you actually saved; renaming a published kumite through the
  convert retry is refused with instructions instead of silently failing; a
  fork always gets a test-fixture pane; and a save or publish whose reply
  arrives after the workspace was closed no longer errors on the dead buffer.
- Kata editor: adding a language and immediately saving or publishing again no
  longer races the id read-back that would have dropped the new language.
- Saving a fetched **private** kumite no longer flips it public: the snippet's
  `secret` flag is read from the API and re-sent on save, as the save code
  always claimed it was. A kata save that Codewars answers with a JSON
  refusal (`success: false`) is now reported as rejected, with the server's
  own message, instead of "saved"; a rejected publish shows the real reason.
- Closing a kata no longer loses work. Unsaved solution edits are written to
  the solution file before the buffer is removed (it used to be force-deleted,
  bypassing Neovim's unsaved-changes protection — including via `:CW focus
  skip`); hiding the Test Cases pane keeps the buffer, so toggling it no longer
  throws away edited test cases and `:CW test` runs what you wrote; buffers left
  behind by language switches are cleaned up with the kata instead of leaking
  for the session; and opening the same kata in a second language no longer
  disables the first one's cleanup.
- Bare `:CW` no longer turns the buffer you had open into the dashboard: a real
  file or unsaved text is left alone and the menu gets its own scratch buffer.
- Switching languages twice in quick succession applies the later choice, not
  whichever reply arrived last; a kata already open in the language a mount
  falls back to is reused instead of opened twice; solution paths with spaces
  open correctly.
- Switching accounts (`:CW cookie` with a different session, or `:CW cookie
  delete`) now drops everything the previous account owned: the completed-kata
  list and details, every cached training session (project/solution ids), the
  detected username, the picker's completed set, and the remembered focus
  kata. Previously only the solutions cache was dropped, so the new account
  could attempt against the old account's session ids, see its kata as
  completed, and stay "Signed in as" the old name.
- `:CW template on` now puts the cursor at the end of your starter code after
  re-wrapping the buffer — not wherever it happened to be (usually inside the
  template's preamble), and not the end of the file, which is the template's
  suffix when there is content after `{{starter}}`.

## [0.3.2] - 2026-08-23

### Added
- Open a kata by its title, not just its slug. `:CW train` and the menu accept
  the name the way the site shows it — "Unique In Order", or "Unique in Order
  (6 kyu)" copied straight from a list — and build the slug the way Codewars
  does.
- Community solutions now show their votes and comments. A one-line box under
  the code carries each solution's **Best Practices** and **Clever** counts and
  how many comments it has; press `c` to open the comment thread in its place
  — rendered, not raw markdown: bold, italics, code spans and links shown as
  such, fenced code kept as a block, author in bold, rank in its kyu colour,
  score green or red, replies indented, spoilers marked —
  `<Tab>` to move between the panes, `]`/`[` or `1`–`0` to page through
  solutions. Everything comes from the solutions page itself — no extra
  requests. `:CW doctor` gains a drift check for this parser.
- Vote on solutions from the popup: `gb` for **Best Practices**, `gv` for
  **Clever** (two-key on purpose — a vote is public, and bare `b`/`v` are
  what you press by reflex in a code buffer); the same chord on a label you
  already voted retracts it. Both
  counts update from the server's reply (whatever Codewars decides about the
  other label is shown, not assumed), and a green check marks the label you
  voted. On the most-solved kata Codewars records the vote but its worker
  times out recounting and answers with an error; the plugin then re-reads
  the page instead of voting again and tells you the vote is recorded. A
  spinner runs from the keypress until the reply, so a slow vote is never
  mistaken for a key that did not register. Note that Codewars keeps one
  vote per solution per user: voting the other label moves it (verified on
  the page, not just the reply), and the site's own buttons do the same.
- The solutions popup highlights its code without setting a filetype, so your
  language servers and ftplugins no longer attach to a throwaway buffer every
  time it opens.
- Fetching solutions shows a spinner, and the parsed page is kept for ten
  minutes so reopening `:CW solutions` on the same kata is instant. Codewars
  ranks the solutions server-side before answering, which takes 1–3 s for most
  kata and up to ~7 s for the most-solved ones; that wait is the server's, not
  the plugin's. Pages are requested compressed (~440 KB → ~57 KB for such a
  kata).
- Custom solution templates. Set `templates.solution.<language>` to a string or
  a function and every new solution buffer starts from it — your imports, your
  helpers, your header. `{{starter}}` is replaced with the code Codewars seeds
  for the kata, so you wrap its graded signature rather than losing it; a
  template without the token replaces the buffer outright and warns once per
  language. An indented token indents every line of the starter to match, so
  `{{starter}}` inside a function body produces code that compiles. Applies to
  `:CW train`, `:CW reset`, language switching, and new kumites. See CONFIGS.md.
- New solution buffers open with the cursor on the last line instead of the
  first. With a template the top of the file is your own boilerplate; the code
  you came to write is at the bottom. A restore-last-position autocmd, if you
  have one, still wins.
- `:CW template on|off` — a global, persisted switch for solution templates,
  plus `:CW template` to report the current state. Turning them off also
  unwraps the kata you have open, and turning them back on re-wraps it, so the
  buffer never disagrees with the setting. The buffer rewrite only proceeds
  when it matches the template exactly; once you have edited the template's own
  lines it says so and changes nothing, rather than guessing which lines to
  delete. Each rewrite is one undo entry.

### Fixed
- Rate limiting is handled instead of corrupting state. A 429 used to surface
  as a bare "http error 429" — or worse, as silently wrong data: the cache
  build read a refused page as "end of this rank" and wrote a truncated
  problem list stamped as fresh, an interactive search reported "No kata
  found", and a rate-limited dashboard left the whole session without an
  identity. GETs now retry with exponential backoff and jitter, honouring
  `Retry-After`; mutating requests never auto-retry a 429 (a duplicate solve
  or publish is worse than a failed one); an aborted cache build refuses to
  write a partial list, and so do the completed-kata and picker paths.
- The same honesty for every other failure: a 5xx or dead connection aborts
  the cache build as partial instead of counting as empty pages; a curl
  failure reaches the caller instead of spinning forever; scraped pages check
  the HTTP status (curl exits 0 on a 429/403, so error pages used to be
  parsed as content and reported as "session expired" or "markup changed").
- The dashboard menu centres vertically from the real window height and
  redraws on any resize, including height-only changes and resizes made from
  a neighbouring split; the pad no longer jumps as the window grows.
- Scratch buffers (solutions popup, kata test-case split) set a real filetype
  name instead of a file extension, so they are actually syntax-highlighted.
- `:checkhealth` no longer reports "unreachable" while a rate-limit retry is
  still in flight, and a late reply cannot write into an already-rendered
  report.

## [0.3.1] - 2026-08-03

### Added
- `:CW focus skip` — skip the kata Today's Focus is currently serving and open the next one. Use it when a kata is not what you want right now; it advances the trainer queue the same way the website does, and the skipped kata's tab closes once the replacement is on screen.

### Changed
- Re-running `:CW focus` now returns the **same** kata until you solve or skip it. Previously every invocation advanced the trainer queue, so quitting a kata and re-opening Today's Focus silently burned the one you were looking at and served a different one. The queue now advances only when you finish a kata or explicitly skip it.

### Fixed
- Finishing a focus kata now advances the trainer queue, so the next `:CW focus` serves something new. Completing a kata does not move the server's pointer by itself, so the kata you just solved was served again — even after restarting Neovim, because the state lives on Codewars' side. If a queue is already stuck on a solved kata, the next `:CW focus` clears it automatically.
- Today's Focus no longer treats a kata solved in one language as solved in another. Completion on Codewars is per-language, so a kata finished in Python could be silently skipped out of your JavaScript queue without ever being attempted in JavaScript.
- Opening a second kata while one is already open no longer fails with `E95: Buffer with this name already exists`. Every test-case panel was named the same thing, and the error aborted the rest of the kata's setup, leaving it without its console or keymaps.
- Raw HTML embedded in a kata or kumite description now renders instead of showing as literal markup. Codewars descriptions are markdown with HTML mixed in — authors use `<blockquote>` for hints, `<br>` for spacing, `<b>`/`<i>` for emphasis, `<center><img>` for diagrams — and the panel renders as markdown, so those tags appeared verbatim. They are now translated to their markdown equivalents. The translation is an allowlist, never a tag stripper: descriptions are full of generic type parameters that look like tags (`List<string>`, `Dictionary<int, string>`), and anything not on the list is left exactly as written. Fenced blocks, inline code and `<pre>` blocks are held aside so a kata whose sample code contains real HTML keeps it.

## [0.3.0] - 2026-07-25

### Added
- **Kata authoring editor** (`:CW kata open <id|url>`): open a kata you author — the draft `:CW kumite convert` creates — and finish it without leaving Neovim. The editor's five text fields (Complete Solution, Initial Solution, Test Cases, Example Test Cases, Description) each get their own buffer, switched with `g1`…`g5` or `:CW kata pane <name>`, so edits in a hidden pane are never lost. `:CW kata meta` edits name, discipline, estimated rank, tags and allow-contributors; `:CW kata validate` runs the solution against its own test cases through the usual result console; `:CW kata save`, `publish`, `unpublish` and `delete` do the rest, with confirmations on publish and delete. A read-only side panel keeps the metadata, pane list and keys in view. Closing with unsaved edits warns (kata drafts are not stashed yet).
- **Leaderboard** (`:CW leaderboard [category]`, menu `l`): top-500 boards for Overall, Completed Kata, Authored Kata & Translations, and Ranks — position, rank-colored user, clan, and honor/score, scraped live from codewars.com.
- **Kumite browsing** (`:CW kumite`, menu `m`): browse Freestyle Sparring with server paging (page/goto/language keys), open any kumite read-only — including directly from a link via `:CW kumite open <id|url>` — with description, author lineage, and fixture shown in the familiar kata-style layout. Works signed out (public view).
- **Kumite fork & run**: `:CW kumite fork` (or `Ctrl-f` in the browser) turns a kumite into an editable local copy; `:CW test` runs your edited code against its fixture in the familiar result console — no server side effects. Signed-out runs prompt to sign in and then resume. Unsaved edits are stashed to the cache on close so nothing is lost.
- **Start a new kumite**: `:CW kumite new [language]` (menu `m` → New) opens a blank workspace with the language's default test framework — write code and a fixture and run it locally.
- **Save a kumite as a draft** (`:CW kumite save`): saves the current workspace to your codewars.com account — a new draft the first time (a forked/new kumite), an in-place update every time after. Signed-out saves prompt to sign in and then resume.
- **Publish a kumite** (`:CW kumite publish`): after saving, publishes the draft publicly — it runs your code against the fixture on the Codewars runner, and only publishes if the tests pass. Confirms first (publishing is public and can't be casually undone).
- **Unpublish a kumite** (`:CW kumite unpublish`): hides a published kumite again (reversible — publish to re-list it).
- **Convert a kumite to a kata** (`:CW kumite convert`): creates a new kata from the kumite (and hides the kumite); confirms first, then reports the new kata's edit URL to finish authoring on codewars.com. A My Drafts list, draft deletion, and in-editor kata authoring arrive in a later phase.
- **Discoverable keys**: the kumite workspace lists its available commands at the top of the description panel, and the browser now shows a light-blue keybinding box (view / fork / next / prev / go-to-page / language) beside the picker, so it's clear what you can do.

### Fixed
- Kumite runs now submit the language's real runtime version, so `:CW test` no longer fails on Python with `ImportError: No module named codewars_test`. Codewars' runner defaults an unversioned submission to a legacy runtime (Python 2.7, which has no `codewars_test`); the snippet JSON never carries a version, so new kumites and forks now fall back to each language's Codewars-default runtime (verified from `/kumite/new`, e.g. Python `3.11`).
- The kumite fixture buffer can be written with `:w` without `E382: Cannot write, 'buftype' option is set`. Like the code buffer it's now an `acwrite` buffer whose `:w` shows the "runs locally — `:CW test`" hint instead of erroring; editing the fixture also updates the dirty `+` marker.
- `:CW` argument parsing no longer swallows URL positionals containing `=` (e.g. `/kumite/…?sel=…` links) as options.
- Kumite code and fixture buffers now get correct syntax highlighting for every Codewars language: the workspace was setting the buffer's filetype to a file extension (e.g. `py`) instead of the real Neovim filetype (`python`), so only languages where those coincide highlighted. A slug→filetype map now covers 56 languages, and the fixture split uses the fixture's own language (BF/Solidity tests are JavaScript, SQL tests are Ruby, etc.). Highlighting still requires a built-in syntax file or a treesitter parser (`:TSInstall <ft>`) for that language.

## [0.2.0] - 2026-07-22

### Added
- **Choose Today's Focus** (`:CW focus [language] [category]`, Katas menu `f`): the server-side Codewars trainer picks your next kata per category — Fundamentals, Rank Up, Practice and Repeat, Beta — with Random served locally from the cached problem list. Re-running a focus serves a fresh kata, exactly like the website.
- Language and category pickers for the focus flow; the language picker lists every supported language and preselects your default.
- Beta kata open cleanly: unranked kata show a `[beta]` label, and their solutions page explains that community solutions unlock after approval.

### Changed
- All four kata-list dropdowns (sort, language filter, difficulty filter, kata language switch) now share one dropdown component.

### Fixed
- JSON `null` from the Codewars API no longer leaks as `vim.NIL` (crashes on beta-kata ranks/stats; potential first-run language auto-detect corruption).
- `:CW solutions` no longer shows a wrong "complete this kata first" message when a kata simply has no solutions yet.
- Trainer requests are never retried on server errors (a retry would silently skip kata in your focus queue), reject malformed or `success=false` responses, and report an expired session as an auth error instead of "endpoint changed".
- A passing attempt that fails to register on codewars.com is now surfaced (and `:CW submit` blocked until you re-attempt) instead of a false "finalized successfully"; locked solutions pages report the real reason instead of "no community solutions yet".
