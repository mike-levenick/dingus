# Releasing Dingus to CurseForge

How it works: pushing a tag like `vX.Y.Z` runs `.github/workflows/release.yml`,
which uses BigWigsMods/packager to build `Dingus-vX.Y.Z-forever.zip`, create a
GitHub release, and upload the zip to CurseForge. The TOC's `## Interface: 16001`
tells the packager it's a WoW Forever addon, so CurseForge tags it with the
Forever game version automatically.

Never paste the CurseForge API token into chat or into any file. It only goes
into the GitHub secret (step 4).

## Steps

- ✅ **Release setup in the repo**: packager config (`.pkgmeta`), `CHANGELOG.md`,
  release workflow, version token in the TOC.
- ⏸ **1. Dry run the build** (GitHub: Actions → Release → Run workflow) and
  check the zip is a single `Dingus/` folder with the TOC, Lua, `LICENSE` and
  `CHANGELOG.md`, detected as WoW Forever.
- ⏸ **2. Create the CurseForge project** (you, in a browser):
  1. Go to https://authors.curseforge.com and sign in.
  2. Create a new project: game **World of Warcraft**, class **Addons**.
  3. Name: **Dingus** (pick another if it's taken, and tell Claude).
  4. Summary and description: write them once the features exist.
  5. Category: something like **Quests & Leveling**.
  6. License: **MIT**. Source/issues link:
     https://github.com/mike-levenick/dingus
  7. Optional: a project logo and a screenshot or GIF of fun mode
     . Screenshots sell it.
  8. Submit. New projects may wait in CurseForge moderation before going live.
- ⏸ **3. Get the project ID.** It's in the "About Project" box on the project
  page. Tell Claude the number; it's not secret.
- ⏸ **4. Create an API token and store it on GitHub** (you):
  1. Create a token at https://authors.curseforge.com/#/settings/api-tokens
     (name it something like `dingus-github`).
  2. In the Claude Code prompt, run:
     `! gh secret set CF_API_TOKEN -R mike-levenick/dingus`
     and paste the token when asked. It isn't shown or saved anywhere else.
- ⏸ **5. Add the project ID to the TOC.** Claude adds
  `## X-Curse-Project-ID: <id>` through a PR.
- ⏸ **6. Tag the release.** Claude pushes the first annotated tag (e.g. `v1.0.0`). The
  workflow builds, creates the GitHub release and uploads to CurseForge.
- ⏸ **7. Check it.** Confirm the file shows on CurseForge with game version
  WoW Forever 1.60.x, and install it through the CurseForge app once to be sure.

## Later releases

1. Add a section to `CHANGELOG.md` for the new version.
2. Merge to `main` through a PR.
3. Tag `vX.Y.Z` on `main` and push the tag. The rest is automatic.
