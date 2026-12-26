# Docs

Extra material for the box sorting mod. None of it is needed to play, and the mod doesn't load any of it. How the mod works is in the [main README](../README.md).

## [simulation.html](simulation.html)

A clickable model of the sorting rules, to try them without starting the game. It has one input box, three sorted boxes, a normal container and some loot. You can:

- drag stacks between boxes, or click a stack and then a box
- close the input box, or press **Sort now**, and watch where each stack goes
- change a box's type or label, and edit what a sorted box receives
- fill the ore box to see what stays behind when a sorted box is full
- step closer to a box or away from it, to see when its label shows

GitHub shows the file as code. To use it, open it on GitHub, press **Download raw file**, and open the download in a browser. It is a single file. It only goes online to load a font from Google Fonts, and works without it.

The items, icons, stack size of 100 and 12 slots per box are samples. The label is drawn as a tag above the box, while the mod puts it in the game's own panel.

## [box-ui-mockup.png](box-ui-mockup.png)

An early sketch of the container window for a normal container, an input box and a sorted box. It was drawn before the mod was built, so the layout and some texts differ from the game. For example, "Also take items no other box wants" is now "Catch-all for leftover items".

## [server-install.md](server-install.md)

Steps for putting the mod on a dedicated Windows server, how to check that it runs, and how to undo it. The steps have not been tried yet.
