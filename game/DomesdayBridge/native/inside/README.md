# The do-nothing probe
What it proves: whether Windows on this PC lets a DLL that was built here, moments ago, be loaded into the game. Nothing else.
`probe.il` is the whole DLL as text: one exported function, `luaopen_domesday_probe`, which returns 0 and does nothing.
`build-probe.cmd` builds `DomesdayProbe.dll` from it with `ilasm.exe`, the assembler that is part of Windows; nothing is downloaded.
The built DLL is never kept in the repository and never shipped: each PC builds its own, because Windows judges every new file afresh.
The watched test, with the owner at the PC and the game saved:
1. Run `build-probe.cmd "<installed mod folder>\native\inside"` and note whether Windows says anything.
2. In the game, by hand: `Bridge.commands.native_step({ step = "probe_inside" })` shows what would be done; add `go = true` to do it.
3. Loaded: the answer is `ok = true`, and `io\native_log.txt` holds the lines. Add `call = true` in a second run to call it once.
4. Refused: the answer carries Windows' own error text. That is a result too: the service then reports `off: helper refused by Windows`, and the outside companion is used.
