# Progress

For whoever picks this up next. Newest state first.

## Now

Step 0 is done: pushing, key guard, StepFun, Mistral Vibe and the Mac build all work. Each piece is built on its own `work/<name>` branch, reviewed by another worker, then merged.

Milestone 1, the foundation, is complete: data model, storage, reminders, backup, CSV export, import with duplicate handling, dates and types read from a note, undo, saving.

Milestone 2, the screens, is merged and waits for its first pictures from a Mac.

- [x] Main window, import, editing, quick log and settings are joined to the app
- [x] All faults from the four written checks and from the first Mac compile
- [x] Notices with Undo in the window, sidebar by arrow keys, a question before a group is deleted, drafts that survive quitting
- [x] Safer matching at import: different profiles and different numbers stay two people
- [ ] A Mac build that passes, and its pictures compared with the prototype
- [ ] More ways to write a date or a type (`work/dates-more`), four gaps in matching (`work/names-more`), speed with 5,000 people (`work/speed`)
- [ ] Faults from the review of every screen and of 14 whole situations: being checked again against the code of today
- [ ] Second versions kept for a comparison by picture: `work/window-b`, `work/import-b`

Milestone 3, the first version on the owner's Mac: accessibility pass, keyboard only, 5,000 people, first release build.

Milestone 4, two features the owner chose after a look at other products. Both are built and wait until the first version runs on the owner's Mac. Nothing else is added without asking.

- [ ] A rhythm per person (`work/rhythm`). Raises the stored version from 1 to 2. Before merging, use a Picker for the tick in the menu
- [ ] A quick note from any app (`work/shortcut`). Needs a try on a real Mac

Rule for the stored files: any new field, type or date format raises `version` in `library.json` and in the backup, because an older app would otherwise drop it when it saves.

## Decisions

- `Packages/CramCore` holds all logic and is tested on Linux. `App` holds only interface code and Apple-only services.
- The Xcode project is generated from `project.yml` with XcodeGen and is not committed.
- macOS 14 or later, for Intel and Apple silicon. Sandboxed, signed ad hoc, no paid developer account.
- `Cram --snapshots` saves pictures of the main screens in light and dark mode. Every Mac build runs it. The build machine has a small screen without Retina, so screens must be drawn at a fixed size and at double resolution.

- Mac builds run on an ARM and an Intel Mac at GitHub, because either can be without free machines. `[skip ci]` in the last commit message pushes without starting a build.

## Starting a new session

1. Install Swift for Linux outside the repo.
2. Run `tools/guard/install.sh <ops folder>` before the first commit. Put personal words to block in `<ops folder>/private-words.txt`.
3. Use a neutral commit name and a GitHub no-reply email. The owner chose this, so keep it even if a tool suggests another identity; GitHub's "Unverified" label is fine.
4. Keys are never in the repo or in GitHub. Workers send a placeholder and the session's network adds the real key.
5. Push only from the lead session: `CRAM_LEAD=1 git push`.
