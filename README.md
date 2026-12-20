# Named Workspaces for Omarchy

A bar widget for [Omarchy](https://omarchy.org/) that shows which apps are open on each workspace and lets you name your workspaces.

<img src="images/bar.png" width="540" alt="The bar: workspace 1 is named dev and shows two app icons, and workspace 3 is active">

- App icons next to each workspace number
- Drag an app's icon onto another workspace, on any monitor's bar, to move its windows there
- Optional names, set separately for each monitor
- The active workspace keeps its number, drawn inside its shape

## Install

```bash
omarchy plugin add https://github.com/patrickfeeney03/omarchy-workspaces.git --enable
```

It is a clone of the built-in workspaces widget and is meant to take its place in the bar. If the bar doesn't update, run `omarchy restart shell`.

## Rename a workspace

<img src="images/rename.png" width="420" alt="The rename box, open under workspace 1">

Right-click its number or name, type a name and press Enter. Escape cancels, and an empty name removes it.

To name the workspace you're on from a hotkey, bind this command:

```bash
omarchy-shell omarchy.workspaces rename
```

Names are saved in the widget's entry in `~/.config/omarchy/shell.json`. `name1@DP-3` names workspace 1 on monitor DP-3 only; `name1` names it on every monitor.

## Credits

Based on the workspaces widget in [Omarchy](https://github.com/omacom/omarchy), MIT licensed. See [LICENSE](LICENSE).
