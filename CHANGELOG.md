# Changelog

## v0.5.0

- Bindings grow with you: when you learn a spell from your class defaults and
  its button is still free, it is bound automatically. Better spells for a
  button in use are only suggested; type `/hbu upgrade` to apply them
- Tanks are pinned to the top automatically (can be turned off; click a tank
  with your pin binding to remove them for the session)
- "Resurrect all" button: every click resurrects the next dead player nobody
  is resurrecting yet
- Pinned players are remembered by player ID, so players who share a first
  name are no longer mixed up
- Fixed: the mana call symbol did not appear on the caller's frame because of
  Forever's surnames
- The mana call now tells you when the game is blocking addon messages
- The binding legend is off by default for new users
- `/hbu test` results and errors are saved to make bug reports easier

## v0.4.0

- Binding legend: a row of icons above the frames shows what is on each mouse
  button and switches while you hold Shift, Ctrl or Alt (can be turned off,
  unbound buttons can be hidden)
- Emergency heal: new click action that cancels the current cast, uses your
  instant-cast cooldown (e.g. Nature's Swiftness) and heals
- Attack through a player: damage spells and the wand can be bound and are
  used on the target of the player you click
- Call for mana: click your mana bar and everyone using Healbuddy sees a mana
  symbol on your frame
- Thin mana bars on the frames of mana users
- Group heal preview: with Prayer of Healing or Circle of Healing bound,
  hovering a player highlights their whole group
- Druids: the "resurrect with heal clicks" option casts Rebirth in combat
- The buff buttons now also appear when a class buff is about to expire

## v0.3.1

- Cooldowns: Power Word: Shield is shown by default; every spell that has a
  cooldown of its own can now be selected, however short

## v0.3.0

- Pin heal targets: a new click action ("Pin heal target", Alt + middle click
  by default) puts up to five players into a larger row at the top
- Rank ladder: the "Ladder" button in the bindings puts three ranks of a spell
  on one mouse button (click, Shift, Ctrl)
- Preview: show 5, 10, 25 or 40 example frames while adjusting the appearance
- Cooldown icons below the mana bar, selectable on the new "Cooldowns" page
- Penance, Holy Shock and Dispel Magic are now offered in the spell list

## v0.2.1

- First public version
- Click-casting on party and raid frames with spell and rank selection
- Mana bar with 5-second rule and regeneration ticks
- Buff and debuff icons, dispel border, aggro border
- Missing class buff indicator and "buff all" button
- Skins and appearance settings
- English and German localization
