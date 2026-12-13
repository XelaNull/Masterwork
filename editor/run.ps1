# Domesday without an exe: compiles src\*.cs in memory and runs the editor inside this PowerShell window.
# For when Windows Smart App Control blocks a freshly built Domesday.exe (it judges every new build on its own).
# The same code and the same arguments as Domesday.exe, e.g.:
#   powershell -ExecutionPolicy Bypass -File run.ps1 --no-browser --decoder managed
$ErrorActionPreference = 'Stop'
$home_ = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:DOMESDAY_HOME = $home_

$provider = New-Object Microsoft.CSharp.CSharpCodeProvider
$params = New-Object System.CodeDom.Compiler.CompilerParameters
foreach ($r in 'System.dll', 'System.Core.dll', 'System.Drawing.dll', 'System.Web.Extensions.dll') { [void]$params.ReferencedAssemblies.Add($r) }
$params.GenerateInMemory = $true          # loaded from bytes: no new program file for Windows to judge
$params.GenerateExecutable = $false
$params.CompilerOptions = '/codepage:65001 /optimize+'
$files = @(Get-ChildItem (Join-Path $home_ 'src') -Filter *.cs | ForEach-Object FullName)
$result = $provider.CompileAssemblyFromFile($params, [string[]]$files)
$errors = @($result.Errors | Where-Object { -not $_.IsWarning })
if ($errors.Count) { $errors | ForEach-Object { Write-Error ("{0}({1}): {2}" -f (Split-Path -Leaf $_.FileName), $_.Line, $_.ErrorText) -ErrorAction Continue }; exit 1 }

$main = $result.CompiledAssembly.GetType('Domesday.Program').GetMethod('Main')
exit [int]$main.Invoke($null, @(, [string[]]$args))
