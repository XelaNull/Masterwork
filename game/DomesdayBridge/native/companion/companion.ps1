<#
    companion.ps1: runs the native service's outside helper for as long as the game runs.

    It compiles src\Companion.cs in memory and runs it inside this PowerShell (no program file is made, so there is
    nothing new for Windows to judge; the same way the save editor's editor\run.ps1 works). The companion then answers the
    mod's requests (io\native_req.txt -> io\native_ans.txt) and ends by itself when the game closes.

    Started two ways:
      * by the mod, hidden, once per start of the game, when the setting "Native helper" is On and no helper
        answers (Scripts\domesday_native.lua); always with -Write;
      * by hand, with one of the two start files beside this one.

      -Io <folder>         the mod's io folder. Left out: the io folder beside this mod's Scripts folder.
      -Write               also compile the write verb in (swap: compare, then write). Without it the companion is
                           read-only: it cannot change a byte of the game, because the code that could is not in it.
      -WaitForGameSec <n>  how long to wait for the game to appear before giving up (120).

    It opens no process but ManorLords-Win64-Shipping.exe. What it does is logged in io\native_log.txt.
#>
param(
    [string]$Io = "",
    [switch]$Write,
    [int]$WaitForGameSec = 120
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Io) { $Io = Join-Path (Split-Path -Parent (Split-Path -Parent $here)) 'io' }
if (-not (Test-Path -LiteralPath $Io -PathType Container)) { Write-Error "The mod's io folder was not found at $Io"; exit 2 }
if ([IntPtr]::Size -ne 8) { Write-Error 'This must run in the 64-bit PowerShell (the game is a 64-bit program).'; exit 2 }
$source = Join-Path $here 'src\Companion.cs'
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Write-Error "The companion's source was not found at $source"; exit 2 }

$provider = New-Object Microsoft.CSharp.CSharpCodeProvider
$params = New-Object System.CodeDom.Compiler.CompilerParameters
foreach ($r in 'System.dll', 'System.Core.dll') { [void]$params.ReferencedAssemblies.Add($r) }
$params.GenerateInMemory = $true          # loaded from bytes: no new program file for Windows to judge
$params.GenerateExecutable = $false
$params.CompilerOptions = '/codepage:65001 /optimize+' + $(if ($Write) { ' /define:WRITE' } else { '' })
$result = $provider.CompileAssemblyFromFile($params, [string[]]@($source))
$errors = @($result.Errors | Where-Object { -not $_.IsWarning })
if ($errors.Count) { $errors | ForEach-Object { Write-Error ("{0}({1}): {2}" -f (Split-Path -Leaf $_.FileName), $_.Line, $_.ErrorText) -ErrorAction Continue }; exit 1 }

$main = $result.CompiledAssembly.GetType('Domesday.Native.Companion').GetMethod('Main')
$companionArgs = [string[]]@('--io', $Io, '--wait-game', "$WaitForGameSec")
exit [int]$main.Invoke($null, @(, $companionArgs))
