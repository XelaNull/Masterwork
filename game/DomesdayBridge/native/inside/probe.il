// probe.il: the do-nothing probe of the native service (game\research\native_service_design_2026-12-13.md, 6 B and 8).
//
// The text of a .NET DLL with ONE exported function, luaopen_domesday_probe, which does nothing but return 0.
// It reads nothing, writes nothing, calls nothing and imports nothing from Windows. Its only use is one question:
// does Windows on this PC let a DLL that was built here, a minute ago, be loaded into the game?
//
// Built by build-probe.cmd with ilasm.exe, the assembler that is part of Windows (it sits beside the C# compiler).
// The built DLL is never kept in the repository and never shipped: every PC builds its own.
// Loaded only by hand: Bridge.commands.native_step({ step = "probe_inside", go = true }) in Scripts\domesday_native.lua.

.assembly extern mscorlib
{
  .publickeytoken = (B7 7A 5C 56 19 34 E0 89)
  .ver 4:0:0:0
}
.assembly DomesdayProbe
{
  .ver 1:0:0:0
}
.module DomesdayProbe.dll
.subsystem 0x0003
// not "IL only": the file carries one entry that ordinary (unmanaged) code may call
.corflags 0x00000000
.vtfixup [1] int64 fromunmanaged at VT_01
.data VT_01 = int64(0)

.class public abstract auto ansi sealed beforefieldinit Domesday.Probe
       extends [mscorlib]System.Object
{
  // the shape Lua expects of a C function: one pointer in, a count of results out (0: none)
  .method public hidebysig static int32 modopt([mscorlib]System.Runtime.CompilerServices.CallConvCdecl) Open(native int L) cil managed
  {
    .vtentry 1 : 1
    .export [1] as luaopen_domesday_probe
    .maxstack 1
    ldc.i4.0
    ret
  }
}
