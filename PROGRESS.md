# Progress

For whoever picks this up next. Newest state first.

## Now

Step 0, checking the setup.

- [x] Key guard installed and tested (`tools/guard`, 19 checks)
- [x] StepFun answers on the Step Plan address as `step-5`, directly and through a separate Claude Code worker
- [ ] Mac build on GitHub Actions
- [ ] Mistral Vibe: installed, waiting for the owner to confirm that pay-as-you-go is off

## Decisions

- `Packages/CramCore` holds all logic and is tested on Linux. `App` holds only interface code and Apple-only services.
- The Xcode project is generated from `project.yml` with XcodeGen and is not committed.
- macOS 14 or later, for Intel and Apple silicon. Sandboxed, signed ad hoc, no paid developer account.
- `Cram --snapshots` saves pictures of the main screens in light and dark mode. Every Mac build runs it.

## Starting a new session

1. Install Swift for Linux outside the repo.
2. Run `tools/guard/install.sh <ops folder>` before the first commit. Put personal words to block in `<ops folder>/private-words.txt`.
3. Use a neutral commit name and a GitHub no-reply email.
4. Keys are never in the repo or in GitHub. Workers send a placeholder and the session's network adds the real key.
5. Push only from the lead session: `CRAM_LEAD=1 git push`.
