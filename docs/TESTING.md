# Manual test procedure in Renoise

These checks need Renoise itself and are done by hand. Offline logic tests
run with `luajit tests/run_tests.lua`.

## 1. Install

```powershell
.\scripts\install-tool.ps1 -RenoiseVersion 3.5.4
```

Restart Renoise, or if it is open use **Tools > Reload All Tools** (this
item is shown when *Preferences > Scripting > Show scripting development
tools* is on).

## 2. Startup

1. Open **Tools > Scripting Terminal & Editor**: no error from
   `RenoisePluginSelector` in the terminal.
2. Right-click an instrument slot in the Instrument Box (top right).
   A **Load VST** submenu is shown.

## 3. Menu layout

1. Open **Load VST**. Expected: every plugin as `Vendor - Plugin`, sorted
   alphabetically by vendor then name, ignoring letter case (`microKORG`
   between `M1` and `MS-20`), `Unknown - ...` last, then a separator,
   **Show Vendor Names** (checked) and **Dump Plugin Info**.
2. Pick a few plugins and compare their vendor with the left pane of the
   **Plugin** tab. A plugin present in VST and VST3 shows `(VST)` and `(VST3)`.
3. Check that the whole list is reachable on screen (scrolling if needed).
4. No effect plugin appears anywhere.
5. Choose **Show Vendor Names**, then open the menu again: vendors are gone,
   the list is sorted by plugin name and the entry is unchecked. Restart
   Renoise: the choice is kept. Choose it again: vendors are back.

## 4. Loading

1. Select an empty slot and choose a plugin: it loads and its editor
   window opens right away.
2. Select a slot that holds samples or another plugin and choose a plugin:
   the slot is replaced without any confirmation.
3. If you have a broken or missing plugin, choosing it shows an error
   message instead of failing silently.

## 5. Rebuild

1. Create a new song (**File > New Song**), then open another song.
2. Open the menu several times after several new songs: no duplicated
   entries.

## 6. Diagnostic

1. Choose **Load VST > Dump Plugin Info**. A message gives the file path.
2. Open `plugin-info-dump.txt` in the tool folder and check that each
   plugin's `name` looks like `Vendor: Plugin`, and that `path` contains
   `/VST3/` or `/VST/`. Send this file back if anything looks wrong.
