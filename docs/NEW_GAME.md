# Start a new game from this template (all from the phone)

1. On github.com (phone browser), open `duffpowell-commits/godot-game-starter` -> **Use this
   template** -> Create a new repository. Name it after the game: that becomes the APK name and the
   package `com.studio3idfox.<name>` (Duff's studio pattern, Dec 17 2026; e.g. Slop Wars is
   `com.studio3idfox.slopwars`). Public keeps Actions free.
   - **Settle the package before the first signed build: it is permanent once an APK ships.**
   - No package segment may start with a digit (that's why the brand segment is `studio3idfox`).
     A game name that starts with one needs its package written in `GAME_PACKAGE` (one line).
   - Delete the starter's `GAME_PACKAGE` file in the new repo: it holds the starter's own package
     (`com.duffpowell.godotgamestarter`, kept because it already shipped), and CI fails a game that
     still declares it. A game whose package already shipped under another name keeps that name in
     `GAME_PACKAGE`. Check: `python3 tools/check_package.py` -> `PACKAGE CHECK PASS`.
   - Replace the starter icon with the game icon and set `config/icon` in project.godot.
   - The coding AI then sets `package/unique_name` in export_presets.cfg to that package.
2. In the new repo add the `KEYSTONE_PASS` secret, same passphrase as every game (docs/SIGNING.md).
3. Tell your coding AI (Claude or Grok): "read AGENTS.md and set up <game>". It renames `config/name` in
   project.godot, fills docs/PITCH.md (game-greenlight), rewrites CLAUDE.md's top, and starts
   Milestone 1 from QUEUE.md. It also copies docs/HANDOFF.md and keeps it current in every PR.
4. First push to main builds the APK: Releases -> dev -> tap the APK to install. Every later build
   offers itself in-game (UPDATE NOW).

## Studio mascot (Duff, Nov 26)
- **The three-eyed fox is in every game as a rare cameo, not a pal**: a small event
  that matters but never ruins a run. Duff OKs the fox art on a card before it's built. Rule + how each game plans its cameo: `docs/MASCOT.md`.

## Marketing setup (required for every new game)

5. Read [the studio marketing playbook](MARKETING.md) before announcing the game. Copy the following checklist into the game's launch plan or `docs/MARKETING.md` and fill it with game-specific details:
   - [ ] Game title, genre, target players, one-sentence hook, and current development stage.
   - [ ] Confirm 3 Eyed Fox Studios branding, approved logo, publisher credits, and splash.
   - [ ] Identify the primary CTA (follow, play demo, wishlist, join playtest) and verified destination URL.
   - [ ] Identify platforms and official account handles; do not assume an account exists.
   - [ ] Prepare a press kit: accurate description, approved images, screenshots, and footage.
   - [ ] Draft three vertical video concepts with audio, captions, and platform-specific copy.
   - [ ] Create a proposed seven-day calendar with America/Chicago times and an approval owner.
   - [ ] Record approval and actual scheduling confirmations; a planned post is not a scheduled post.
   - [ ] Add links to published posts and review engagement and game plays after 24 hours and seven days.
6. At each playable milestone, refresh the marketing assets and release notes. Never announce unshipped features as playable or publish automatically without approval.
7. Before public launch, verify the playable build, download link, studio identity, mobile compatibility where applicable, and post URLs. Use the tracking fields in `docs/MARKETING.md` for accountability.
