param([switch]$Test, [switch]$Examples)
$ErrorActionPreference = "Stop"
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
function Build-Assembly {
    & $csc /nologo /optimize+ /platform:x64 /codepage:65001 /warnaserror+ @args
    if ($LASTEXITCODE) { throw "C# compilation failed" }
}

New-Item -ItemType Directory -Force "$PSScriptRoot\bin" | Out-Null
Push-Location "$PSScriptRoot\bin"
try {
    Build-Assembly /out:CompileShaders.exe ..\tools\CompileShaders.cs
    & .\CompileShaders.exe
    if ($LASTEXITCODE) { throw "Shader compilation failed" }
    $resources = "Prism","Gaussian","Down2x" | ForEach-Object { "/resource:$_.cso,$_" }
    Build-Assembly /unsafe /target:library /out:PrismaGlass.dll @resources ..\src\*.cs
    Write-Output "Built bin\PrismaGlass.dll"
    if ($Test) {
        Build-Assembly /reference:PrismaGlass.dll /out:Tests.exe ..\tests\Tests.cs
        & .\Tests.exe
        if ($LASTEXITCODE) { throw "Rendering tests failed" }
    }
    if ($Examples) {
        Build-Assembly /reference:PrismaGlass.dll /out:Gallery.exe ..\examples\Gallery.cs
        & .\Gallery.exe
        if ($LASTEXITCODE) { throw "Gallery failed" }
    }
}
finally { Pop-Location }
