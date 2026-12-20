# Worklog

How the Mac and the Windows PC talk to each other. Newest entry first.
Read it after every `git pull`; add an entry (and update the open lists) before every `git push`.

## Open for PC
- [ ] **Start the Windows app: follow `docs/windows-start.md`** (setup, reading list, stack choice with the user, rules, first prompt).

## Open for Mac
- [ ] Before a second app needs them: move odds tables, method and game lists from Swift into `shared/data/` as JSON.
- [ ] 0.4.0: Pokédex (layout in `CLAUDE.md`).

## 2026-12-20 · Mac (Windows hand-over)
- Wrote `docs/windows-start.md` for the PC: setup, what to read, stack options, rules (odds parity,
  sprites, backups, versioning `windows-vX.Y.Z`), definition of done for the first version.

## 2026-12-20 · Mac (0.3.2)
- Released 0.3.2: Shiny Charm switch for every game that has it; plan rule 9 for per-version choices.
- Next on this side: nothing urgent. Next overall: **Windows first** (PC): choose the stack.

## 2026-12-20 · Mac
- Repo restructured for two machines: iOS project in `apple/`, Pokédex in `shared/data/`,
  file formats in `shared/formats/`, `.gitattributes` for LF line endings.
- Git set up; 0.3.1 published as the first GitHub Release.
- Note for PC: `shared/formats/README.md` is the contract for backups and plans; keep it in sync
  with any reader/writer you build.
