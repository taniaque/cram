# Progress

For whoever picks this up next. Newest state first.

## Now

Step 0 is done: pushing, key guard, StepFun, Mistral Vibe and the Mac build all work.

Milestone 1, the foundation, is in progress. Each piece is built on its own `work/<name>` branch and merged after review.

- [x] Data model (`Model`, `CalendarDay`)
- [ ] `lists`: dates in words, type detection, people list
- [ ] `library`: storage on disk and the operations that change it
- [ ] `import`: LinkedIn CSV and duplicate handling
- [ ] `outbound`: reminders, backup, CSV export
- [ ] `design`: colours, type styles, building blocks

Next: app state and Mac services, then the main window, then import screens, quick log and settings.

## Decisions

- `Packages/CramCore` holds all logic and is tested on Linux. `App` holds only interface code and Apple-only services.
- The Xcode project is generated from `project.yml` with XcodeGen and is not committed.
- macOS 14 or later, for Intel and Apple silicon. Sandboxed, signed ad hoc, no paid developer account.
- `Cram --snapshots` saves pictures of the main screens in light and dark mode. Every Mac build runs it. The build machine has a small screen without Retina, so screens must be drawn at a fixed size and at double resolution.

## Starting a new session

1. Install Swift for Linux outside the repo.
2. Run `tools/guard/install.sh <ops folder>` before the first commit. Put personal words to block in `<ops folder>/private-words.txt`.
3. Use a neutral commit name and a GitHub no-reply email.
4. Keys are never in the repo or in GitHub. Workers send a placeholder and the session's network adds the real key.
5. Push only from the lead session: `CRAM_LEAD=1 git push`.
