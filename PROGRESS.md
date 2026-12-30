# Progress

For whoever picks this up next. Newest state first.

## Now

Step 0 is done: pushing, key guard, StepFun, Mistral Vibe and the Mac build all work.

Milestone 1, the foundation, is complete apart from its first Mac build. Each piece is built on its own `work/<name>` branch, reviewed by a second worker, then merged.

- [x] Data model, dates in words, type detection, people list
- [x] Storage on disk and the operations that change it
- [x] Reminders, backup, CSV export
- [x] Colours, type styles, building blocks
- [x] Import from LinkedIn and Contacts, with duplicate handling
- [ ] App state, undo, saving, Mac services: merged, first Mac build still to come, second review under way

Milestone 2, the screens, is under way.

- [x] App icon
- [x] Data safety tests: random edits, interrupted saves, backup, export, repeated imports
- [x] Everyday wording for dates and types
- [x] Import rules in one readable place; relatives who share a phone stay two people
- [x] Tests for damaged files, odd text, time zones and a week of reminders
- [ ] Main window: version A is joined to the app, version B waits on `work/window-b` for a comparison by picture
- [ ] Import, editing, quick log and settings are joined to the app; a second import screen waits on `work/import-b`
- [ ] Fixes from four written checks: window (`work/window-fix`), editors (`work/flows-fix`), privacy (`work/privacy-fix`), app rules into the core (`work/window-tests`)
- [ ] The reminder switch and hour in Settings have no effect yet; notices are only shown in the note box; deleting a group needs a question first; a failed save must be tried again when quitting

Rule for the stored files: any new field, type or date format raises `version` in `library.json` and in the backup, because an older app would otherwise drop it when it saves.

Then: join the screens to the app, compare screenshots with the prototype, accessibility pass, first release build.

## Decisions

- `Packages/CramCore` holds all logic and is tested on Linux. `App` holds only interface code and Apple-only services.
- The Xcode project is generated from `project.yml` with XcodeGen and is not committed.
- macOS 14 or later, for Intel and Apple silicon. Sandboxed, signed ad hoc, no paid developer account.
- `Cram --snapshots` saves pictures of the main screens in light and dark mode. Every Mac build runs it. The build machine has a small screen without Retina, so screens must be drawn at a fixed size and at double resolution.

## Starting a new session

1. Install Swift for Linux outside the repo.
2. Run `tools/guard/install.sh <ops folder>` before the first commit. Put personal words to block in `<ops folder>/private-words.txt`.
3. Use a neutral commit name and a GitHub no-reply email. The owner chose this, so keep it even if a tool suggests another identity; GitHub's "Unverified" label is fine.
4. Keys are never in the repo or in GitHub. Workers send a placeholder and the session's network adds the real key.
5. Push only from the lead session: `CRAM_LEAD=1 git push`.
