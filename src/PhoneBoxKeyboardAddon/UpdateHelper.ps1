param(
    [Parameter(Mandatory=$true)][string]$PackagePath,
    [Parameter(Mandatory=$true)][string]$InstallDirectory,
    [Parameter(Mandatory=$true)][int]$ParentPid,
    [Parameter(Mandatory=$true)][string]$Version,
    [Parameter(Mandatory=$true)][string]$ExpectedSha256
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$appName = 'PhoneBoxKeyboardAddon.exe'
$launcherName = 'Abrir-Configuracoes.exe'
$appTarget = Join-Path $InstallDirectory $appName
$launcherTarget = Join-Path $InstallDirectory $launcherName
$appStage = Join-Path $InstallDirectory ($appName + '.new')
$launcherStage = Join-Path $InstallDirectory ($launcherName + '.new')
$appBackup = Join-Path $InstallDirectory ($appName + '.backup')
$launcherBackup = Join-Path $InstallDirectory ($launcherName + '.backup')
$log = Join-Path $env:TEMP 'PhoneBoxKeyboardAddon-update.log'
$resultDir = Join-Path $env:APPDATA 'PhoneBoxKeyboardAddon'
$resultFile = Join-Path $resultDir 'update-result.txt'
$updateFailure = $null
$appReplaced = $false
$launcherReplaced = $false
$newProcess = $null
$launcherWasPresent = $false

function Write-UpdateLog([string]$Message) {
    try { Add-Content -LiteralPath $log -Value ("[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $Message) } catch { Write-Verbose $_.Exception.Message }
}
function Write-UpdateResult([string]$Status, [string]$ResultVersion) {
    New-Item -ItemType Directory -Path $resultDir -Force | Out-Null
    $temporaryResult = $resultFile + '.tmp'
    $content = $Status + [Environment]::NewLine + $ResultVersion
    [System.IO.File]::WriteAllText($temporaryResult, $content, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporaryResult -Destination $resultFile -Force
}


function Test-FlatPackageArchive([string]$Path) {
    $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        if ($archive.Entries.Count -lt 7 -or $archive.Entries.Count -gt 100) {
            throw 'O pacote contém uma quantidade inesperada de arquivos.'
        }

        $entryMap = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
        [long]$expandedBytes = 0
        foreach ($entry in $archive.Entries) {
            $name = [string]$entry.FullName
            if ([string]::IsNullOrWhiteSpace($name) -or $name -ne $entry.Name -or
                $name.Contains('/') -or $name.Contains('\') -or $name.Contains(':') -or
                $name -in @('.', '..')) {
                throw "Caminho não permitido no pacote: $name"
            }
            if ($entryMap.ContainsKey($name)) { throw "Arquivo duplicado no pacote: $name" }
            if ($entry.Length -gt 200MB) { throw "Arquivo acima do limite permitido: $name" }
            $expandedBytes += $entry.Length
            if ($expandedBytes -gt 400MB) { throw 'O pacote excede o limite total de conteúdo descompactado.' }
            $entryMap.Add($name, $entry)
        }

        foreach ($required in @($appName, $launcherName, 'install.ps1', 'uninstall.ps1', 'README.md', 'LICENSE', 'PhoneBoxPackage.manifest')) {
            if (-not $entryMap.ContainsKey($required)) { throw "Arquivo obrigatório ausente: $required" }
        }
        if ($entryMap[$appName].Length -lt 100000 -or $entryMap[$launcherName].Length -lt 100000) {
            throw 'Um dos executáveis do pacote é muito pequeno ou inválido.'
        }

        $manifestEntry = $entryMap['PhoneBoxPackage.manifest']
        if ($manifestEntry.Length -lt 100 -or $manifestEntry.Length -gt 1MB) {
            throw 'O manifesto do pacote está fora do tamanho permitido.'
        }
        $manifestStream = $manifestEntry.Open()
        try {
            $reader = [System.IO.StreamReader]::new($manifestStream, [System.Text.Encoding]::UTF8)
            try { $manifest = $reader.ReadToEnd() | ConvertFrom-Json -ErrorAction Stop }
            finally { $reader.Dispose() }
        }
        finally { $manifestStream.Dispose() }

        if ($manifest.format -ne 'PhoneBoxKeyboardAddonPackageManifest:v1' -or
            $null -eq $manifest.files -or @($manifest.files).Count -eq 0) {
            throw 'Formato do manifesto interno inválido.'
        }

        $expected = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($item in $manifest.files) {
            $name = [string]$item.name
            $hash = [string]$item.sha256
            if ([string]::IsNullOrWhiteSpace($name) -or $name -ne [System.IO.Path]::GetFileName($name) -or
                $name -in @('.', '..') -or $name.Contains(':') -or
                $name -ieq 'PhoneBoxPackage.manifest' -or
                $hash -notmatch '^[A-Fa-f0-9]{64}$' -or -not $expected.Add($name)) {
                throw "Entrada inválida ou duplicada no manifesto: $name"
            }
            if (-not $entryMap.ContainsKey($name)) { throw "Arquivo listado no manifesto não existe no ZIP: $name" }

            $entryStream = $entryMap[$name].Open()
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $actual = [BitConverter]::ToString($sha.ComputeHash($entryStream)).Replace('-', '').ToLowerInvariant()
            }
            finally { $sha.Dispose(); $entryStream.Dispose() }
            if (-not [string]::Equals($actual, $hash, [StringComparison]::OrdinalIgnoreCase)) {
                throw "SHA-256 interno não corresponde para $name"
            }
        }

        if ($entryMap.Count -ne ($expected.Count + 1)) { throw 'O ZIP contém arquivos extras ou não listados no manifesto.' }
        foreach ($name in @($appName, $launcherName, 'install.ps1', 'uninstall.ps1', 'README.md', 'LICENSE')) {
            if (-not $expected.Contains($name)) { throw "O manifesto não lista o arquivo obrigatório $name" }
        }
    }
    finally { $archive.Dispose() }
}

function Get-FileProductVersion([string]$Path) {
    return [string][System.Diagnostics.FileVersionInfo]::GetVersionInfo($Path).ProductVersion
}

function Wait-ForNewInstance([System.Diagnostics.Process]$Process, [string]$ExpectedVersion) {
    $portFile = Join-Path $env:APPDATA 'PhoneBoxKeyboardAddon\control-panel.port'
    Add-Type -AssemblyName System.Net.Http
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.UseProxy = $false
    $handler.AllowAutoRedirect = $false
    $client = [System.Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(2)
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        while ([DateTime]::UtcNow -lt $deadline) {
            $Process.Refresh()
            if ($Process.HasExited) { throw 'O novo processo encerrou antes de confirmar sua inicialização.' }
            try {
                if (Test-Path -LiteralPath $portFile -PathType Leaf) {
                    $portText = (Get-Content -LiteralPath $portFile -Raw).Trim()
                    $port = 0
                    if ([int]::TryParse($portText, [ref]$port) -and $port -ge 47831 -and $port -le 47851) {
                        $response = $client.GetAsync("http://127.0.0.1:$port/health").GetAwaiter().GetResult()
                        try {
                            if ($response.IsSuccessStatusCode) {
                                $payload = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
                                if ($payload.running -eq $true -and $payload.version -eq $ExpectedVersion) {
                                    return $true
                                }
                            }
                        }
                        finally { $response.Dispose() }
                    }
                }
            }
            catch [System.Exception] {
                # The app may still be binding its loopback listener.
            }
            Start-Sleep -Milliseconds 500
        }
        throw 'A nova versão não respondeu ao endpoint local de saúde dentro de 15 segundos.'
    }
    finally { $client.Dispose(); $handler.Dispose() }
}

try {
    if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'A versão recebida não segue MAJOR.MINOR.PATCH.' }
    if ($ExpectedSha256 -notmatch '^[A-Fa-f0-9]{64}$') { throw 'O SHA-256 esperado é inválido.' }
    if (-not (Test-Path -LiteralPath $PackagePath -PathType Leaf)) { throw 'O pacote baixado não existe.' }

    $expectedInstallDirectory = [System.IO.Path]::GetFullPath(
        (Join-Path $env:LOCALAPPDATA 'Programs\PhoneBoxKeyboardAddon')
    ).TrimEnd('\')
    $actualInstallDirectory = [System.IO.Path]::GetFullPath($InstallDirectory).TrimEnd('\')
    if (-not [string]::Equals($actualInstallDirectory, $expectedInstallDirectory, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'A pasta de destino não corresponde à instalação padrão do usuário.'
    }
    if (-not (Test-Path -LiteralPath $actualInstallDirectory -PathType Container)) {
        throw 'A pasta de instalação não existe.'
    }
    if (([System.IO.File]::GetAttributes($actualInstallDirectory) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'A pasta de instalação não pode ser um link ou junction.'
    }

    Write-UpdateLog "Aguardando encerramento do processo $ParentPid."
    try { Wait-Process -Id $ParentPid -Timeout 45 -ErrorAction Stop } catch {
        if (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue) { throw 'O complemento não encerrou no prazo esperado.' }
    }
    if (-not (Test-Path -LiteralPath $appTarget -PathType Leaf)) { throw "Executável instalado não encontrado: $appTarget" }
    if (([System.IO.File]::GetAttributes($appTarget) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'O executável instalado não pode ser um link ou junction.'
    }

    $actualHash = (Get-FileHash -LiteralPath $PackagePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $ExpectedSha256.ToLowerInvariant()) { throw 'O pacote mudou após a verificação SHA-256; atualização cancelada.' }

    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Test-FlatPackageArchive -Path $PackagePath

    $archive = [System.IO.Compression.ZipFile]::OpenRead($PackagePath)
    try {
        $appEntry = $archive.Entries | Where-Object { $_.FullName -ceq $appName } | Select-Object -First 1
        $launcherEntry = $archive.Entries | Where-Object { $_.FullName -ceq $launcherName } | Select-Object -First 1

        foreach ($pair in @(@{Name=$appName; Entry=$appEntry}, @{Name=$launcherName; Entry=$launcherEntry})) {
            $inputStream = $pair.Entry.Open()
            try {
                $targetStage = if ($pair.Name -eq $appName) { $appStage } else { $launcherStage }
                $outputStream = [System.IO.File]::Open($targetStage, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
            }
            finally { $inputStream.Dispose() }
        }
    }
    finally { $archive.Dispose() }

    foreach ($stage in @($appStage, $launcherStage)) {
        if (-not (Test-Path -LiteralPath $stage -PathType Leaf)) { throw "Arquivo temporário não foi extraído: $stage" }
        if (([System.IO.File]::GetAttributes($stage) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Arquivo temporário inesperado: $stage"
        }
        if ((Get-FileProductVersion $stage) -ne $Version) {
            throw "O ProductVersion de $(Split-Path -Leaf $stage) não corresponde à release $Version."
        }
    }

    if (Test-Path -LiteralPath $appBackup) { Remove-Item -LiteralPath $appBackup -Force }
    if (Test-Path -LiteralPath $launcherBackup) { Remove-Item -LiteralPath $launcherBackup -Force }
    $launcherWasPresent = Test-Path -LiteralPath $launcherTarget -PathType Leaf

    [System.IO.File]::Replace($appStage, $appTarget, $appBackup, $true)
    $appReplaced = $true
    if ($launcherWasPresent) {
        [System.IO.File]::Replace($launcherStage, $launcherTarget, $launcherBackup, $true)
    }
    else {
        [System.IO.File]::Move($launcherStage, $launcherTarget)
    }
    $launcherReplaced = $true

    Write-UpdateLog "Executável principal e launcher atualizados para $Version."
    $newProcess = Start-Process -FilePath $appTarget -ArgumentList '--background' -WorkingDirectory $InstallDirectory -PassThru
    [void](Wait-ForNewInstance -Process $newProcess -ExpectedVersion $Version)

}
catch {
    $updateFailure = $_
}
if ($null -eq $updateFailure) {
    Write-UpdateLog 'Nova versão iniciou e respondeu ao endpoint /health com a versão esperada.'
    foreach ($backup in @($appBackup, $launcherBackup)) {
        try { if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force } }
        catch { Write-UpdateLog ("Backup mantido: " + $_.Exception.Message) }
    }
    Remove-Item -LiteralPath (Split-Path -Parent $PackagePath) -Recurse -Force -ErrorAction SilentlyContinue
    try { Write-UpdateResult 'success' $Version } catch { Write-UpdateLog ("Falha ao registrar a conclusão da atualização: " + $_.Exception.Message) }
}
else {
    Write-UpdateLog ("Falha: " + $updateFailure.Exception.Message)

    if ($newProcess -and -not $newProcess.HasExited) {
        try {
            Stop-Process -Id $newProcess.Id -Force -ErrorAction Stop
            Wait-Process -Id $newProcess.Id -Timeout 10 -ErrorAction SilentlyContinue
        }
        catch { Write-UpdateLog ("Não foi possível encerrar a nova instância antes do rollback: " + $_.Exception.Message) }
    }

    if ($launcherReplaced) {
        try {
            if ($launcherWasPresent -and (Test-Path -LiteralPath $launcherBackup)) {
                if (Test-Path -LiteralPath $launcherTarget) { Remove-Item -LiteralPath $launcherTarget -Force }
                [System.IO.File]::Move($launcherBackup, $launcherTarget)
                Write-UpdateLog 'Launcher anterior restaurado.'
            }
            elseif (-not $launcherWasPresent -and (Test-Path -LiteralPath $launcherTarget)) {
                Remove-Item -LiteralPath $launcherTarget -Force
            }
        } catch { Write-UpdateLog ("Falha ao restaurar o launcher: " + $_.Exception.Message) }
    }

    $restored = $false
    if ($appReplaced -and (Test-Path -LiteralPath $appBackup)) {
        try {
            if (Test-Path -LiteralPath $appTarget) { Remove-Item -LiteralPath $appTarget -Force }
            [System.IO.File]::Move($appBackup, $appTarget)
            $restored = $true
            Write-UpdateLog 'Versão anterior restaurada.'
        } catch { Write-UpdateLog ("Falha ao restaurar backup do aplicativo: " + $_.Exception.Message) }
    }

    if (Test-Path -LiteralPath $appTarget) {
        try {
            Start-Process -FilePath $appTarget -ArgumentList '--background' -WorkingDirectory $InstallDirectory | Out-Null
            if (-not $restored) { Write-UpdateLog 'Versão instalada anteriormente reiniciada após falha.' }
        } catch { Write-UpdateLog ("Falha ao reiniciar o complemento: " + $_.Exception.Message) }
    }
    try { Write-UpdateResult 'failure' $Version } catch { Write-UpdateLog ("Falha ao registrar o resultado da atualização: " + $_.Exception.Message) }
    foreach ($stageFile in @($appStage, $launcherStage)) {
        if (Test-Path -LiteralPath $stageFile) { Remove-Item -LiteralPath $stageFile -Force -ErrorAction SilentlyContinue }
    }
    exit 1
}
