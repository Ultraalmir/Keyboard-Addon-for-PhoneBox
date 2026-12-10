[CmdletBinding()]
param([switch]$HostedIntegration)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$artifacts = Join-Path $root 'artifacts'
$zip = Join-Path $artifacts 'PhoneBoxKeyboardAddon-signed-win-x64.zip'
[xml]$project = Get-Content (Join-Path $root 'src\PhoneBoxKeyboardAddon\PhoneBoxKeyboardAddon.csproj') -Raw
$version = [string]($project.Project.PropertyGroup | Select-Object -First 1).Version
$work = Join-Path ([IO.Path]::GetTempPath()) ('PhoneBox-test-' + [guid]::NewGuid())
$package = Join-Path $work 'candidate'
$appName = 'PhoneBoxKeyboardAddon.exe'
$launcherName = 'Abrir-Configuracoes.exe'
New-Item -ItemType Directory -Path $work | Out-Null
try {
    Expand-Archive -LiteralPath $zip -DestinationPath $package
    foreach ($name in @($appName, $launcherName)) {
        $exe = Join-Path $package $name
        if ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion -cne $version) {
            throw "Unexpected ProductVersion in $name"
        }
    }
    Write-Host "Both packaged executables passed the legacy version check: $version."
    if (-not $HostedIntegration) { return }
    if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted') { throw 'This integration test requires a fresh GitHub-hosted Windows runner.' }
    $install = Join-Path $env:LOCALAPPDATA 'Programs\PhoneBoxKeyboardAddon'
    $data = Join-Path $env:APPDATA 'PhoneBoxKeyboardAddon'
    if ((Test-Path $install) -or (Test-Path $data)) { throw 'Expected a clean runner profile.' }

    $oldZip = Join-Path $work 'previous.zip'
    Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/Ultraalmir/Keyboard-Addon-for-PhoneBox/releases/download/v1.5.5/PhoneBoxKeyboardAddon-signed-win-x64.zip' -OutFile $oldZip
    if ((Get-FileHash $oldZip).Hash -ne '34fd8e19ea7a71f7c63758e06d43c9f6fc2e931648525597c5878d8ac99a398a') { throw 'Unexpected 1.5.5 fixture.' }
    $old = Join-Path $work 'old'
    Expand-Archive $oldZip $old
    & (Join-Path $old 'install.ps1')
    $readme = Join-Path $package 'README.md'
    $originalReadme = [IO.File]::ReadAllBytes($readme)
    try {
        [IO.File]::AppendAllText($readme, 'changed')
        try { & (Join-Path $package 'install.ps1'); throw 'Modified package accepted.' }
        catch { if ($_.Exception.Message -notlike '*ZIP oficial*') { throw } }
        if ([Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $install $appName)).ProductVersion -notlike '1.5.5*') {
            throw 'Installer modified the installation before validating the package.'
        }
    }
    finally { [IO.File]::WriteAllBytes($readme, $originalReadme) }
    $settings = Join-Path $data 'settings.json'
    $preferences = '{"schemaVersion":3,"uiLanguage":"en","showTrayIcon":false,"shortcutsEnabled":false}'
    [IO.File]::WriteAllText($settings, $preferences)

    # Exercise rollback after replacing the app but before replacing the launcher.
    $oldAppHash = (Get-FileHash (Join-Path $install $appName)).Hash
    $oldLauncherHash = (Get-FileHash (Join-Path $install $launcherName)).Hash
    $helper = Join-Path $work 'UpdateHelper-1.5.5.ps1'
    Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Ultraalmir/Keyboard-Addon-for-PhoneBox/d797dba32bccf688577cdd4479aacb6fc5cf6ed2/src/PhoneBoxKeyboardAddon/UpdateHelper.ps1' -OutFile $helper
    if ((Get-FileHash $helper).Hash -ne 'a84e4bc3cbe8cc43e0ba4aca0c5ceaf5133573bb3701238c4bdc2b8ea31c787a') { throw 'Unexpected 1.5.5 update helper.' }
    function Invoke-TestUpdate {
        $stage = New-Item -ItemType Directory -Path (Join-Path $work ([guid]::NewGuid().ToString()))
        $copy = Join-Path $stage.FullName 'update.zip'
        Copy-Item $zip $copy
        $finished = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList '/d /c exit 0' -WindowStyle Hidden -Wait -PassThru
        & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $helper -PackagePath $copy -InstallDirectory $install -ParentPid $finished.Id -Version $version -ExpectedSha256 (Get-FileHash $copy).Hash
    }
    $locked = [IO.File]::Open((Join-Path $install $launcherName), 'Open', 'Read', 'Read')
    try { Invoke-TestUpdate } finally { $locked.Dispose() }
    if ((Get-FileHash (Join-Path $install $appName)).Hash -ne $oldAppHash -or
        (Get-FileHash (Join-Path $install $launcherName)).Hash -ne $oldLauncherHash) { throw 'Rollback did not preserve the old executable pair.' }
    $log = Join-Path $env:TEMP 'PhoneBoxKeyboardAddon-update.log'
    if (-not (Select-String -LiteralPath $log -Pattern 'restaurad' -Quiet)) { throw 'Rollback was not exercised.' }

    # Rollback restarts the old instance. The real panel exits before running its helper.
    Get-Process -Name PhoneBoxKeyboardAddon -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq (Join-Path $install $appName) } |
        ForEach-Object { Stop-Process -Id $_.Id -Force; $_.WaitForExit() }
    Invoke-TestUpdate
    if ($LASTEXITCODE -ne 0) { throw 'Update from 1.5.5 failed.' }
    $port = [int](Get-Content (Join-Path $data 'control-panel.port') -Raw)
    $origin = "http://127.0.0.1:$port"
    if ((Invoke-RestMethod "$origin/health").version -ne $version) { throw 'Health version mismatch.' }
    $html = (Invoke-WebRequest -UseBasicParsing "$origin/").Content
    $token = [regex]::Match($html, 'name="phonebox-request-token"\s+content="([0-9A-Fa-f]{64})"').Groups[1].Value
    if (-not $token) { throw 'Missing panel session token.' }
    foreach ($invalid in @('', 'invalid')) {
        $headers = @{}
        if ($invalid) { $headers['X-PhoneBox-Token'] = $invalid }
        try {
            Invoke-RestMethod "$origin/api/capture" -Method Post -Headers $headers -ContentType 'application/json' -Body '{"active":false}'
            throw 'Accepted an unauthorized request.'
        }
        catch [Net.WebException] { if ([int]$_.Exception.Response.StatusCode -ne 403) { throw } }
    }
    Invoke-RestMethod "$origin/api/capture" -Method Post -Headers @{'X-PhoneBox-Token'=$token} -ContentType 'application/json' -Body '{"active":false}' | Out-Null
    if ((Get-Content $settings -Raw | ConvertFrom-Json).uiLanguage -ne 'en') { throw 'Update lost preferences.' }
    & (Join-Path $package 'install.ps1')
    if ((Get-Content $settings -Raw | ConvertFrom-Json).uiLanguage -ne 'en') { throw 'Manual install lost preferences.' }
    Write-Host 'Passed migration with the 1.5.5 helper, replacement rollback, health and HTTP integration.'
}
finally {
    # Only the unique temporary fixture belongs to this test.
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
