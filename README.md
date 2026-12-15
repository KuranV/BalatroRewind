# Balatro Rewind

A Steamodded mod that adds a **Rewind** button to the in-game Options menu, just under "New Run".
Choose **10s, 20s, 30s, 40s, 50s or 60s** to go back that much play time.

- Only works in singleplayer. The button is hidden while you're in a Multiplayer or Co-op lobby.
- The mod takes a snapshot whenever the game saves itself: each time a hand is drawn, and on blind select, shop, round end and pack opening.
  A rewind goes to the newest snapshot that is at least that many seconds old.
  If there isn't one, it goes to the oldest snapshot it has.
- Time spent paused or in menus doesn't count.
- History is kept in memory for the last 60 seconds. It is cleared when you start a new run, continue a run or go back to the main menu.

## Install
Copy this folder into your `Mods` directory, next to Steamodded.
