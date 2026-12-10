[CmdletBinding()]
param(
    [ValidateSet('win-x64')]
    [string]$Runtime = 'win-x64',
    [switch]$SkipSelfTest
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$appProject = Join-Path $repoRoot 'src\PhoneBoxKeyboardAddon\PhoneBoxKeyboardAddon.csproj'
$launcherSource = Join-Path $repoRoot 'src\SettingsLauncher'
$appPublishDir = Join-Path $repoRoot 'artifacts\publish'
$launcherPublishDir = Join-Path $repoRoot 'artifacts\publish-launcher'

Write-Host 'PhoneBox Keyboard Add-on - publicação Windows' -ForegroundColor Cyan
Write-Host "Projeto principal: $appProject"
Write-Host "Launcher: $launcherSource"

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw '.NET 10 SDK não encontrado. Instale em https://dotnet.microsoft.com/download/dotnet/10.0'
}

Push-Location $repoRoot
try {
    $version = (& dotnet --version).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível consultar a versão do SDK .NET.' }
    if (-not $version.StartsWith('10.')) {
        throw "Este projeto exige o SDK .NET 10; SDK detectado: $version."
    }

    dotnet restore $appProject
    if ($LASTEXITCODE -ne 0) { throw 'Falha no restore do projeto principal.' }

    dotnet build $appProject --configuration Release --no-restore
    if ($LASTEXITCODE -ne 0) { throw 'Falha na compilação do projeto principal.' }

    if (-not $SkipSelfTest) {
        dotnet run --project $appProject --configuration Release --no-build -- --self-test
        if ($LASTEXITCODE -ne 0) { throw 'Os testes internos falharam.' }
    }

    foreach ($directory in @($appPublishDir, $launcherPublishDir)) {
        if (Test-Path $directory) { Remove-Item $directory -Recurse -Force }
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }

    dotnet publish $appProject --configuration Release --runtime $Runtime --self-contained true `
        -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
        --output $appPublishDir
    if ($LASTEXITCODE -ne 0) { throw 'Falha na publicação do aplicativo.' }

    # Keep the native launcher compatible with the version and size checks in 1.5.5.
    [xml]$metadata = Get-Content -LiteralPath $appProject -Raw
    $releaseVersion = [string]$metadata.Project.PropertyGroup.Version
    $header = "#define LAUNCHER_VERSION " + $releaseVersion.Replace('.', ',') + ",0`n" +
        '#define LAUNCHER_VERSION_TEXT "' + $releaseVersion + '"'
    Set-Content -LiteralPath (Join-Path $launcherPublishDir 'launcher-version.h') -Value $header -Encoding ascii
    $art = Join-Path $repoRoot 'src\PhoneBoxKeyboardAddon\Web'
    $resource = Join-Path $launcherPublishDir 'launcher.o'
    $nativeExe = Join-Path $launcherPublishDir 'Abrir-Configuracoes.exe'
    & windres -I $launcherPublishDir -I $art -O coff -i (Join-Path $launcherSource 'launcher.rc') -o $resource
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar os recursos do launcher.' }
    & gcc -m64 -Os -s -municode -mwindows (Join-Path $launcherSource 'launcher.c') $resource -lshell32 -lole32 -luuid -o $nativeExe
    if ($LASTEXITCODE -ne 0) { throw 'Falha na compilação do launcher nativo.' }
    if ((Get-Item -LiteralPath $nativeExe).Length -lt 100000) { throw 'Launcher incompatível com o atualizador da versão 1.5.5.' }

    $appExe = Join-Path $appPublishDir 'PhoneBoxKeyboardAddon.exe'
    $launcherExe = Join-Path $launcherPublishDir 'Abrir-Configuracoes.exe'
    if (-not (Test-Path $appExe -PathType Leaf)) { throw 'O executável principal publicado não foi encontrado.' }
    if (-not (Test-Path $launcherExe -PathType Leaf)) { throw 'O launcher Abrir-Configuracoes.exe não foi encontrado.' }

    Write-Host "Aplicativo: $appExe" -ForegroundColor Green
    Write-Host "Launcher:   $launcherExe" -ForegroundColor Green
    Write-Host 'Publicação concluída.' -ForegroundColor Green
}
finally {
    Pop-Location
}
