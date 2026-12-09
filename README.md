# Mr. Mythical: Gradient Grinder

> **How much of Raider.IO's score colours your characters light, and the push that adds the most. The in-game version of the Gradient Grinder on [mrmythical.com](https://mrmythical.com/gradient).**

## What Does This Addon Do?

Raider.IO colours every Mythic+ score, from white through green, blue and purple to orange. Gradient Grinder lays that scale out as a bar and lets each of your max-level characters light one stretch of it, ending at its own colour. A character whose colours a better character already lit takes the next free stretch below. A full bar takes 13 characters, and colour higher up the bar is worth more: the **gradient score** is how much of the bar's worth you light, out of 100.

The rules are the site's own, ported line for line and checked against the site's results.

---

**❤️ Support development on [Patreon](https://www.patreon.com/c/mrmythical)** - Help keep Mr. Mythical and all our addons updated and feature-rich!

---

## Key Features

### **Your Gradient**

- **Gradient Score**: Your score out of 100, coloured where it stands on the bar
- **The Bar**: Raider.IO's colours, lit where your characters light them and dimmed where they do not, with a tick for each character
- **Best Push**: The push that adds the most for each point of score, in words: *Take Braunerr from 2,900 to 3,140: +2.4*
- **Your Characters**: Highest first, in Raider.IO colours, with the share of the bar each one lights
- **Leave One Out**: Untick a character to leave it out of your gradient
- **Share**: Copy a link to the gradient on mrmythical.com

Characters are recorded as you log in to them (and after each run), so log in to each max-level character once. The window says how old the oldest score is. As on the site, only max-level characters count.

### **Other Players**

Public profiles from mrmythical.com come with each release:

- **Tooltips**: *Gradient Grinder 72.1 · main Braunerr* on players you mouse over, on group leaders in the Group Finder, and on applicants to your group
- **Their Gradient**: `/gg Name-Realm` (or `/gg target`) shows a player's gradient, bar and characters, with a link to their Mr. Mythical page

A player without a public profile on mrmythical.com, or one newer than the addon's data, is not found; the addon says which date its data is from.

### **Commands**

- `/gg` or `/gradient` - Open or close your gradient
- `/gg Name-Realm` - A player's public profile
- `/gg target` - Your target's public profile
- `/gg forget Name-Realm` - Remove one of your characters from the list
- `/gg help` - All commands

The window also opens from the **addon compartment** (the AddOns button by the minimap) and from a key binding under *Key Bindings → AddOns → Mr. Mythical*.

## Data

The addon cannot go online. Two data files come with each release, written by the Mr. Mythical leaderboard server:

- `Data/ScoreTiers.lua`: Raider.IO's score colours for the season
- `Data/Profiles.lua`: public Gradient Grinder profiles from mrmythical.com

## Development

Tests are plain Lua, run from the repository root:

```
lua tests/gradient_test.lua       # the Lua port against the site's own results
lua tests/profile_index_test.lua  # finding profiles by character
lua tests/recorder_test.lua       # recording rules: max level, seasons, leaving out
lua tests/ui_smoke_test.lua       # the whole addon against a stand-in frame API
```

The parity fixture (`tests/fixtures/gradient-parity.lua`) is made by running the site's `gradient.ts` with the SvelteKit repository's own `tsx`; nothing is written into that repository:

```
node ../../SvelteKit/node_modules/tsx/dist/cli.mjs scripts/gradient-parity.mts ../../SvelteKit
```

`node scripts/fetch-score-tiers.mjs` fills `Data/ScoreTiers.lua` from Raider.IO by hand (the server does it for releases).

### Release notes

Tagged releases are packaged by the BigWigsMods packager (`.github/workflows/release.yml`). The `.toc` has no `X-Curse-Project-ID` or `X-Wago-ID` yet: the CurseForge and Wago projects do not exist. Add both lines once they do, or the packager will only make a GitHub release.

## More Tools & Resources

Visit **[MrMythical.com](https://mrmythical.com)** for additional Mythic+ & Raid tools.

**[Mr. Mythical: Mythic+ Dashboard & Tooltips](https://github.com/Mr-Mythical/MrMythicalAddon)** - Keystone tooltips with rewards and score gains, and a dashboard for planning runs.

## Author

**Braunerr** - Addon developer

---

*Part of the Mr. Mythical addon ecosystem.*
