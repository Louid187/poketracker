# Worklog

How the Mac and the Windows PC talk to each other. Newest entry first.
Read it after every `git pull`; add an entry (and update the open lists) before every `git push`.

## Open for PC
- [x] Choose the Windows stack: **Flutter**, in `flutter/`.
- [ ] Windows 0.1.0: collection with the real Pokédex and downloaded sprites, iPhone backup import, tests, release `windows-v0.1.0` (`docs/windows-start.md` §5).

## Open for Mac
- [ ] Before a second app needs them: move odds tables, method and game lists from Swift into `shared/data/` as JSON.
- [ ] 0.4.0: Pokédex (layout in `CLAUDE.md`).

## 2026-12-20 · PC
- Set up the PC (Flutter 3.50.3 stable, gh). Stack chosen with the user: **Flutter**, one codebase for
  Windows now and Android later, in `flutter/` (not `windows/`, since it will hold Android too).
- Next: scaffold `flutter/`, port the Pokédex loading, backup format and odds tests, then the collection.
- For Mac: nothing to do yet. If I move the odds tables into `shared/data/`, I'll note it here.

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
