# MeSoThorny

Never forget to keep your group thorny. MeSoThorny watches your party or raid and puts up a clickable button for everyone missing your buff:

- **Druids:** Thorns
- **Warlocks:** Fire Shield (your Imp's spell, so the buttons show only while the Imp is out)

Click a button to cast the buff on that player. The buttons work in combat too.

Made for **WoW Forever** (interface `16001`). No other addons needed. It does nothing on other classes.

## Features

- **One button per player who needs the buff.** Each shows their name in class color, and either "missing" or the time left. Out of range players are dimmed.
- **Refresh before it drops:** a player also gets a button when their buff has less than your chosen number of minutes left. At 0 you're reminded only once it's gone.
- **Works in combat:** the buttons are secure action buttons, like action bars and raid frames, so a click casts even mid-fight. See [In combat](#in-combat) for how they behave.
- **Edit Mode:** open Edit Mode (Game Menu > Edit Mode) and drag the blue MeSoThorny box to move the buttons.
- **Keybind:** Key Bindings > AddOns > MeSoThorny > "Buff the top member in the list".
- **Minimap button** with a tooltip that lists who needs the buff.

## Options

Options > AddOns > MeSoThorny, or `/thorny`:

| Option | What it does |
|---|---|
| Enabled | Turns the buttons on or off. |
| Remind When Under | Minutes left at which a player gets a button again (0 = only when missing). Up to 9 for Thorns, 29 for Fire Shield. |
| Show the Minimap Button | Shows or hides the minimap button. |
| Button Position: Reset | Puts the buttons back near the middle of the screen. |

## Commands

| Command | What it does |
|---|---|
| `/thorny` or `/mesothorny` | Open the options |
| `/thorny toggle` | Turn the reminders on or off |
| `/thorny reset` | Reset the button position |
| `/thorny debug` | Print what the addon sees for each group member (useful in bug reports) |

**Minimap button:**
- **Click:** open the options.
- **Shift-click:** list who needs the buff in chat.
- **Right-click:** turn the reminders on or off.

## In combat

During combat the game locks secure buttons: no addon can show, hide, move or retarget them until combat ends. MeSoThorny works within that:

- When combat starts, the buttons already showing stay where they are. Every other group member gets a hidden button after them.
- In combat a button appears when its player needs the buff and fades out once they have it.
- **A hidden button is still there and still clickable.** Clicking an empty spot inside the list in combat can cast the buff on someone who already has it.
- When combat ends, the list closes up again to just the players who need the buff.
- The game can hide aura details in combat. If a player's buff can't be read, their button keeps its last state. If only the time left is hidden, the buff counts as up.

## Good to know

- Any Thorns or Fire Shield counts, including ones from another druid or warlock.
- The keybind clicks the top button. Out of combat that's always someone who needs the buff. In combat it may be a hidden slot.
- The position is saved per character, not in your Edit Mode layout, so it's the same in every layout.

## Install

1. Download the latest release, or this repository as a ZIP.
2. Put the folder in `World of Warcraft\_forever_\Interface\AddOns\`. The folder must be named exactly `MeSoThorny`.
3. Restart the game, or `/reload` if it was already running.

## Issues

Found a bug or have an idea? Open an [issue](../../issues). Please include the output of `/thorny debug`.

## AI disclosure

Much of this addon's code was written with the help of an AI coding assistant (Claude). It's tested in game and maintained by me, but it hasn't been audited line by line. Any destructive behavior (updating bars, buying things, etc.) is human audited prior to release. Please report anything that misbehaves.

## Credits

- Bundles LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0, each under its own license.

World of Warcraft is a trademark of Blizzard Entertainment. This addon is not affiliated with or endorsed by Blizzard or the WoW Forever team.

## License

This addon's own code is released into the public domain under [The Unlicense](LICENSE): use it, copy it, change it, sell it, no attribution needed.

Not covered:
- Everything in `Libs/` keeps its original license (LibStub: public domain; CallbackHandler-1.0: BSD, see its `LICENSE.txt`; LibDataBroker-1.1 and LibDBIcon-1.0: their authors' terms).
