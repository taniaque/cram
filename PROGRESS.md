# Progress

For whoever picks this up next. Newest state first.

## Now

Step 0 is done: pushing, key guard, StepFun, Mistral Vibe and the Mac build all work. Each piece is built on its own `work/<name>` branch, reviewed by another worker, then merged.

Milestone 1, the foundation, is complete: data model, storage, reminders, backup, CSV export, import with duplicate handling, dates and types read from a note, undo, saving.

Milestone 2, the screens, is merged. Allies builds, starts and quits on a real Mac, and every build photographs its windows.

- [x] Main window, import, editing, quick log and settings are joined to the app
- [x] Notices with Undo in the window, sidebar by arrow keys, a question before a group is deleted, drafts that survive quitting
- [x] Safer matching at import, more ways to write a date or a type, speed with 5,000 people
- [x] A restore brings back people deleted since the backup. Old notifications go away when a follow-up moves
- [x] Design decisions after a look at how other apps behave: editing a person, contact links, search by typing, dragging a person onto a group, correcting history by clicking on it, ticking off a promise, words that are a date shown in blue and refusable, differences shown at import
- [x] First comparison with the prototype: sidebar in one line, "Last time" shows what was said, one header for all sheets
- [x] The search also looks in the notes, under "In your notes", with the words around the hit
- [x] Late people can be spread over the next two weeks in one step, from the heading "Late" or the People menu
- [x] The import counts what really changes and names it per person
- [x] Family members on a person's page, contacts or not, with birthdays. A link is stored once, on one person, and shown on both
- [x] Birthdays for contacts too, and a notification on the day for everyone's, family included. The owner chose this on 30 December 2026. On the day the person also stands in Today until something is logged with them
- [x] Tests that operate the real app on the Mac builder (`UITests`, `scripts/test-mac.sh`): all 34 passed on macOS 26 and macOS 15 on 30 December 2026, the first run without a failure
- [x] Corrections from a check of the whole app against 14 real situations
- [x] Corrections for VoiceOver, keyboard and dark mode from a check of the whole app
- [x] Today is a screen of its own for the day, and its filter moved into Everyone as "Due". The owner asked for this on 30 December 2026: Today looked like Everyone with a filter. The design came after a look at planners, briefings, plant care and other apps: the date and one sentence, a strip of seven days, "Talk to" with the note unfolding in place, "You promised", "Birthdays", "Worth a hello" with one person a day, "Done today". The rules are `DayPlan` in AlliesCore
- [x] More spark on Today and a small card for a person, both asked for by the owner on 30 December 2026: a sun whose rays light up as the day is done, movement when someone is ticked off, a greeting. The card opens from the week, promises, birthdays, "Worth a hello" and "Done today"; the full profile stays one click away
- [x] Photos in the circles, from Apple Contacts, asked for by the owner on 30 December 2026. A small square JPEG stands in the person's own record, so backup, undo and deletion include it. A ring in the group's colour stays around it. Whoever has no photo keeps the initials. The sample people have drawn portraits
- [x] Today is about people, not tasks. The owner said on 30 December 2026: "Dont make it a todo app. Strictly relationship management." So the circles to tick, the list "You promised" and "Done today" are gone. Each person shows what was last talked about and how long ago, a promise is part of that line, up to three people are worth a hello, and "In touch today" closes the page. This rule holds for every screen: no checkboxes, no task lists, no "done"
- [x] Corrections from two more checks of the whole app: keyboard and search on Today, saving at once, reminders that open a closed window, family links. The sun is always full and turns when somebody was reached; it no longer measures the day
- [x] A guide for the owner in `docs/GUIDE.md`, written against the code
- [x] The freeze of the clicking tests is gone since each circle in the week is a button of its own. On the Intel builder the icon service of macOS never answers, which looks the same, so that one only builds and takes the pictures. `scripts/test-mac.sh` records what the app does (`sample-*.txt` in the failures)
- [x] Two people who share an email address and only half of a name are asked about at import, never joined silently. One page's words about a family member stay off the other page. Only one copy of Allies runs at a time
- [x] Introductions, asked for by the owner on 30 December 2026 after a look at research and other apps: one note stands in both histories, names are found after "introduced" and the like (`IntroductionFinder`), and "Met through" on a person's page with "Introduced you to" on the other side
- [x] "Worth a hello" reaches people nobody has written about yet, at most one in three while others are left, from different groups where possible. Newly imported people wait a week, then take turns
- [x] The import shows everything it joins, changes or leaves out: joined entries, who somebody is in Allies with "Not the same person", different LinkedIn addresses and birthdays, a file that was cut off, cards without a name
- [x] The keyboard: recordings of the clicking tests showed two causes for the lost keys. macOS hands the keyboard to the sidebar at launch and after a change of screen (`keepKeyboard` in `MainWindowView` holds it for half a second), and SwiftUI asks the list about keys before the note inside it (`Keyboard.isWriting`). On macOS 26 all tests about it pass. A focused scroll view does nothing with its keys either, so `PageScroller` moves the page opened from Today
- [x] Speed with 5,000 people and 40,000 entries: loading takes under half a second here, one change to the lists a quarter. Names are compared letter by letter first, which gives the same order as the full comparison
- [x] Reach: VoiceOver hears what the arrows choose, undo, and answers in the import, "+3" in the week opens a list, Tab leaves a long text, Escape always leaves the import, stronger lines, words and outlines with Increase Contrast or without colour. Declined after a look: larger text sizes, which macOS does not offer to apps like this one
- [x] "Don’t suggest" for a person, agreed with the owner on 30 December 2026: they and their history stay, but Allies starts nothing by itself for them, so no "Worth a hello", no birthdays of theirs or their family's, no month added by "Got in touch". A follow-up the owner sets still counts. It is stored as `quiet` and raised the stored version from 1 to 2
- [x] "Jonas introduced us" becomes data, asked for by the owner on 30 December 2026: a note that tells who introduced the owner fills "Met through", `Introductions.all` gives one record for each introduction (who, whom, to whom, when) for later questions, and Settings exports them. Stores nothing new
- [x] People who never replied, asked for by the owner the same day. Not a tag on the person: the note that got no answer is marked, "No reply" lasts until the next note, they have a list of their own in Everyone, and "Worth a hello" leaves them out. Raises the stored version from 2 to 3

Milestone 3, the first version on the owner's Mac: accessibility pass, keyboard only, 5,000 people, first release build.

- [x] First build with every check green, run 52842127842 at `2f4d0d6`: 563 logic tests, and all 40 clicking tests on macOS 15 and macOS 26. The Intel Mac builds and photographs only
- [x] `Allies-macos-15.zip` of that run was sent to the owner on 30 December 2026
- [ ] The owner has installed and opened it. Not yet seen on a real Mac: the import from Contacts with real people, and a reminder arriving as a notification

Milestone 4, two features the owner chose after a look at other products. Nothing else is added without asking.

- [x] A rhythm per person: "Every 3 months", and the next follow-up comes by itself. It raised the stored version to 5. Choosing one for a person who is not suggested takes that back; "Don’t suggest" clears both the day and the rhythm
- [x] A quick note from any app with Control-Command-L, in a small window that leaves the other app in front. Joined with the rhythm on 1 January 2027, when the owner said yes to both. Run 53098676261: all 46 clicking tests pass on macOS 15 and macOS 26, three of them for these two

Milestone 5, assistants, asked for by the owner on 31 December 2026: Claude and others add people, notes, follow-ups and pictures through MCP. The plan is in `docs/ASSISTANTS.md`. Off by default, add only at first.

- [x] The connection, the mailbox and `find_people`, checked with the real app on every Mac build (`scripts/check-assistant.sh`)
- [x] The picture helper `AlliesPictures`, the only part with a right to go online, checked in the same place. Run 52921643701: green on macOS 26 and Intel; macOS 15 followed in run 53068619009
- [x] Logic: the tools that add, the list of changes, waiting pictures, hidden people
- [x] Interface: Settings, the question for a new assistant, "From assistants", the sidebar line, `Allies.mcpb` for Claude. Run 53075029906: all 43 clicking tests and the conversation with the real app passed on macOS 15 and macOS 26, and the conversation on Intel
- [ ] The owner tries it with Claude on their own Mac. Nobody has opened `Allies.mcpb` in the Claude app yet; only the official packaging tool has accepted it
- [ ] Later, with the owner: letting an assistant read notes, and letting it change what is there

Second opinion on the whole app, asked for by the owner on 1 January 2027. A model that wrote none of it read all of it and named 17 points, each checked against the code: no crash and no way to the notes for an assistant.

- [x] Fixed: a follow-up set while "Edit person" was open was lost; a click beside the small family and "Met through" windows lost what was typed; an import could add somebody twice who was added during the review; "Take back" could delete a note the owner had rewritten; a date before "see her again" was missed and one after "don't need to" was taken; the introductions export read the wrong way round; a picture could arrive after assistants were turned off; no limit on the length of an email address from an assistant
- Left on purpose: an introduction moves the follow-up of both people, and a file that cannot be read stays where it is
- Known and left: two different copies of Allies started in the same instant could write over each other; a crash between two files can leave an introduction on one page only; an export is readable for others for an instant before it is closed to them

Then the lead read the whole app line by line, asked for by the owner the same day. Every fault below was first shown by a failing test or traced in the code, and most of them came with the corrections above.

- [x] A family popover that closes on half a birthday keeps the name and the note. Escape cancels in every small window, also when no field has the keyboard (`onEscape`)
- [x] Import from Contacts: after comparing again, a row does what it shows, and the bottom line says again how many possible matches stay out
- [x] Dates in a note: what was planned sets the day, whatever is told after it. "Had a catch up on Monday", "She didn't get back to me" and "We haven't spoken in 2 years" set nothing. 2,240 made-up notes were read by the old and the new version, and each kind of difference was looked at
- [x] Pictures waiting for somebody who was deleted, and the addresses refused for them, go away at the next start
- [x] A typed birthday is asked about before "Show" on a possible duplicate throws it away
- [x] The introductions list finds first names with a hyphen or an apostrophe
- [x] The owner asked on 1 January 2027 how a stranger would see the app, and chose three changes. Nobody is called late any more: the list says "Waiting", the page "Last in touch 3 weeks ago", and red only marks what cannot be and removing. The note box is the one place to record a contact; its button is "Got in touch" while nothing is written and "Save" after. An empty Allies shows what Today will look like and asks for five people, and new people are suggested at once while there is nobody else to suggest
- [x] Two bugs the clicking tests found on macOS 26: Escape in a field of the family editor saved instead of dropping the change, because a text field closes the popover before the shortcut hears the key (`onEscapeInPopover` listens in both places); and a menu whose label has a `Spacer` only opened on its words until it got a `contentShape`
- [x] The name and the logo, agreed with the owner on 1 January 2027: **Allies**, and two joined links, drawn in `App/Icon/icon.svg` and `icon-small.svg`. Before that the app was called Cram. Everything carries the new name (`io.github.taniaque.allies`, `.alliesbackup`, `AlliesCore`) except the GitHub address, `tools/guard` and its `CRAM_LEAD`. Nobody had installed the app yet, so no data had to move. Turned down: Speak Soon, Coffee Soon, Write Soon, Entente. Build 53137250250 passed on all three Macs, and its `Allies.zip` was sent to the owner
- [x] The three changes passed on all three Macs: build 53129285165, 1 January 2027
- Known and left: a reminder for two people still arrives when one of them was reached
- macOS 26 tells the content of a popover too late that it closed. The view that opens a popover holds what is typed in it and saves when the binding turns false. Run 53113120300 at `6e0b405`, the first with that: every check green on all three Macs

The last bug hunt before version 1.0, asked for by the owner on 2 January 2027: a program outside the repo made about 16,000 random changes with undo, saving, import and backup between them and lost nothing; a model that wrote none of the code read it in five parts; the lead read every screen.

- [x] Undo goes on after the window was closed. Every new window brings its own `UndoManager`, so `AppModel` keeps the steps and registers them again
- [x] "Edit person" no longer shows today as the next follow-up when none is set
- [x] "Got in touch" leaves a later day alone, and an import never replaces a picture
- [x] Contacts brings the middle name and "Jr.", and a Chinese, Japanese or Korean name the right way round (`ContactName`). "Jan Berg" here and "Jan van den Berg" there are asked about
- [x] "Met again on Friday" and "last Monday" set nothing; "No reply to that email" is no reply
- [x] An assistant is no longer held up by changes that are gone, its search has a limit, and the review says when a note moved the follow-up
- [x] "Show what assistants added" leaves an open editor alone; an import or a new person begun from a search on Today shows Everyone; "Show" in the quick note is there only for somebody saved; of two people with one name, "already in Allies" names the one at the organisation typed
- [x] Before version 1.0 the compiler's index of every name showed what nothing used any more: the design gallery, two ways to save and two to restore that only tests called, and a few leftovers. All of it is gone
- [x] Found by the clicking tests on the way to version 1.0, run 53273395491: stopped hard with its window closed, Allies came back without a window, every time, because macOS restores what was open. It now ignores that (`ApplePersistenceIgnoreState` in `Start`). Window > Allies (Command-0) brings a closed window back, a command that shows something in it opens it first, and nothing is done to somebody while the window is closed (`WindowState.isOpen`). The Apple menu lists Allies among the recent items, so a test that looks for "Allies" asks the Window menu only
- [x] First build on macOS 27, run 53281537257: the app and its pictures are right and 54 of 55 clicking tests passed. The last one showed a real fault: an open submenu closed when the line at the bottom ("Saved.") left after six seconds. The line now waits while a menu is open (`NoticeBar`). The tests go through submenus with the arrow keys, and look for "Delete group" in the right-click menu only, since the menu bar has one too
- [x] Version 1.0 is ready: run 53290558395 at `cbff885`, all 733 logic tests and all 55 clicking tests on macOS 27 on 2 January 2027. `Allies.zip` of that run was sent to the owner
- [ ] The owner publishes it as release `v1.0` on GitHub, because a Claude session may not create releases and GitHub Actions only builds and tests. Until then the links to the newest release in README.md and docs/GUIDE.md lead nowhere

Rule for the stored files: any new field, type or date format raises `version` in `library.json` and in the backup, because an older app would otherwise drop it when it saves.

## Decisions

- Who does what: workers on the Mistral API write the code first, StepFun where the API cannot, the other one reviews, the lead writes the specs, reviews, corrects and merges. Vibe is not used beyond 96% of its allowance. On 30 December 2026 both the Mistral API allowance and the StepFun credits were used up, so no worker runs before the Mistral API resets on 1 January 2027, and "No reply" and "Jonas introduced us" were reviewed by the lead alone.
- `Packages/AlliesCore` holds all logic and is tested on Linux. `App` holds only interface code and Apple-only services.
- The Xcode project is generated from `project.yml` with XcodeGen and is not committed.
- macOS 14 or later, for Apple silicon only, as the owner decided on 2 January 2027. Sandboxed, signed ad hoc, no paid developer account. The Release build runs with the hardened runtime and without debugger rights, so other programs cannot look inside it; `scripts/build-mac.sh` stops if that changes.
- `Allies --snapshots` saves pictures of the main screens in light and dark mode. Every Mac build runs it. Each screen is shown in a real window and `scripts/build-mac.sh` photographs it. The build machine has no Retina screen, so the pictures are at single resolution.
- `Allies --snapshots --store` shows the scenes and headlines for the App Store pages, in windows four times as large. The build photographs them into `screenshots/store`; the lead sets them on pages of 2880 x 1800. Letting the app draw its own views (`cacheDisplay`) was tried and leaves out the sidebar and the person page

- Mac builds run on one Mac at GitHub, with the newest macOS only, as the owner decided on 2 January 2027. That is macOS 27, which GitHub calls `xcode-27`; macOS 15 and macOS 26 were tested until then, and macOS 14 never was. `[skip ci]` in the last commit message pushes without starting a build.

## Starting a new session

1. Install Swift for Linux outside the repo.
2. Run `tools/guard/install.sh <ops folder>` before the first commit. Put personal words to block in `<ops folder>/private-words.txt`.
3. Use a neutral commit name and a GitHub no-reply email. The owner chose this, so keep it even if a tool suggests another identity; GitHub's "Unverified" label is fine.
4. Keys are never in the repo or in GitHub. Workers send a placeholder and the session's network adds the real key.
5. Push only from the lead session: `CRAM_LEAD=1 git push`.
