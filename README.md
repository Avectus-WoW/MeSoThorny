# MeSoThorny

Never forget to keep your group thorny. MeSoThorny watches your party or raid and puts up a clickable button for everyone missing your buff:

- **Druids:** Thorns
- **Warlocks:** Fire Shield (your Imp's spell, so the buttons show only while the Imp is out)

Click a button to cast the buff on that player. The buttons work in combat too.

Made for **WoW Forever** (interface `16001`). No other addons needed. It does nothing on other classes.

## Features

- **One button per player who needs the buff**, in one of two looks:
  - **List:** a row with their name in class color, the damage per hit your cast would do, and either "missing" or the time left.
  - **Icons:** a row of spell icons with their name underneath. A red border means missing, and a countdown on the icon means it's running low. The small number in the corner is your expected damage per hit.
- **Out of range** players are dimmed.
- **Tanks only:** optionally list only players marked as tank.
- **Expected damage:** shown when your rank and spell power can be read. Hover a button to see the math, and the damage of the buff they have now when the game shares it.
- **Refresh before it drops:** a player also gets a button when their buff has less than your chosen number of minutes left. At 0 you're reminded only once it's gone.
- **Works in combat:** the buttons are secure action buttons, like action bars and raid frames, so a click casts even mid-fight. See [In combat](#in-combat) for how they behave.
- **Edit Mode:** open Edit Mode (Game Menu > Edit Mode, the **Edit Mode** button in the options, or `/thorny edit`). Sample buttons appear in your current look; drag the blue MeSoThorny box to move them.
- **Preview:** `/thorny preview` (or **Preview** in the options) shows the same samples and blue box without Edit Mode, to check the look or move it. Combat turns it off.
- **Strongest caster only:** when several MeSoThorny users in the group cast the same buff, only the one with the strongest version gets the buttons. See [Groups with more than one caster](#groups-with-more-than-one-caster).
- **Keybind:** Key Bindings > AddOns > MeSoThorny > "Buff the top member in the list".
- **Minimap button** with a tooltip that lists who needs the buff.

## Options

Options > AddOns > MeSoThorny, or `/thorny`:

| Option | What it does |
|---|---|
| Enabled | Turns the buttons on or off. |
| Display | List (rows) or Icons. |
| Grow Direction | Down, Up, Right or Left: which way more buttons are added, in both List and Icons. The first button stays put. |
| Show Tanks Only | On by default. Only players marked as tank get a button: the Tank role (Role Check or Set Role) or the raid's Main Tank assignment. That includes you when you're the tank. With nobody marked as tank, there are no buttons, solo too. |
| Tank Mode | Druids, on by default. When you're the tank and a stronger druid has Thorns duty, you still get an entry for yourself while your Thorns is missing or low. Clicking it whispers that druid instead of casting. |
| Remind When Under | Minutes left at which a player gets a button again (0 = only when missing). Up to 9 for Thorns, 29 for Fire Shield. |
| Leave It to a Stronger Caster | When another MeSoThorny user casts a stronger version of your buff, only they get the buttons (on by default). |
| Whisper the Stronger Druid When I Tank | Druids: while you tank without Thorns, whisper the stronger druid once to ask for it (on by default). The message is on the Tank Whisper page. |
| Show the Minimap Button | Shows or hides the minimap button. |
| Button Position: Reset | Puts the buttons back near the middle of the screen. |

## Commands

| Command | What it does |
|---|---|
| `/thorny` or `/mesothorny` | Open the options |
| `/thorny toggle` | Turn the reminders on or off |
| `/thorny edit` | Open Edit Mode to move the buttons |
| `/thorny preview` | Show or hide sample buttons and a box to move them |
| `/thorny reset` | Reset the button position |
| `/thorny message <text>` | Set the tank whisper (druids). `/thorny message` shows it, `/thorny message reset` restores the default. |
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

## Groups with more than one caster

MeSoThorny users in the same party or raid tell each other how strong their buff is. Druids are compared with druids and warlocks with warlocks. The strongest caster gets the buttons. Everyone else's stay hidden, and their minimap tooltip says who they're leaving it to.

- **Strength** is the rank's damage per hit plus 6% of the caster's spell power in that school: Nature for Thorns, Fire for Fire Shield. The game doesn't expose spell coefficients. 6% is the community-measured value for Thorns on Forever. **For Fire Shield, 6% is an assumption:** its real scaling hasn't been measured, so it uses the Thorns value for now. Improved Imp isn't counted.
- **Ties** go to the name that comes first alphabetically, so exactly one caster wins.
- **Fallback:** if the strongest caster dies, goes offline, leaves the group, dismisses their Imp, turns MeSoThorny off or isn't heard from for about three minutes, the next strongest gets the buttons. This works in combat too.
- **Tank Mode (Thorns only):** when you're a druid marked as tank and a stronger druid has Thorns duty, you get no cast buttons, but an entry for yourself still appears while your Thorns is missing or running low: marked "ask", on the other side of the first button from the way the list grows. Clicking it whispers that druid your Tank Whisper message. It's a plain button that never casts, so it works in combat too.
- **Tank whisper (Thorns only):** when you're a druid marked as tank, your own Thorns is missing or running low, and a stronger MeSoThorny druid is in the group, MeSoThorny whispers them once: "May I please have Thorns, thank you." Only druids are whispered. It asks again only after Thorns has been back up, never more than once a minute. Change the message on the **Tank Whisper** options page or with `/thorny message <text>`. Turn it off with **Whisper the Stronger Druid When I Tank**.
- **Fire Shield** only counts warlocks whose Imp is out with Fire Shield on its pet bar. Summoning or dismissing the Imp updates the group right away.
- Players without MeSoThorny aren't counted, because they can't say how strong they are.
- Turn off **Leave It to a Stronger Caster** to always get the buttons yourself.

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
