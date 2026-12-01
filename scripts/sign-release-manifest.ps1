[CmdletBinding()]
param(
    [string]$UpdaterSourcePath = 'src/PhoneBoxKeyboardAddon/UpdateManager.cs',
    [string]$ChecksumPath = 'artifacts/SHA256SUMS.txt',
    [string]$SignaturePath = 'artifacts/SHA256SUMS.txt.sig'
)

$ErrorActionPreference = 'Stop'
$environmentVariable = 'PHONEBOX_UPDATE_SIGNING_PRIVATE_KEY'
$privateKeyPem = [Environment]::GetEnvironmentVariable($environmentVariable)

try {
    if ([string]::IsNullOrWhiteSpace($privateKeyPem)) {
        throw "Configure o secret $environmentVariable antes de criar releases."
    }
    if (-not (Test-Path -LiteralPath $UpdaterSourcePath -PathType Leaf)) {
        throw "Código do atualizador não encontrado: $UpdaterSourcePath"
    }
    if (-not (Test-Path -LiteralPath $ChecksumPath -PathType Leaf)) {
        throw "Manifesto de checksums não encontrado: $ChecksumPath"
    }

    $updaterSource = [System.IO.File]::ReadAllText($UpdaterSourcePath, [System.Text.Encoding]::UTF8)
    $publicKeyMatch = [regex]::Match(
        $updaterSource,
        '(?s)private\s+const\s+string\s+UpdatePublicKeyPem\s*=\s*"""(?<pem>.*?)""";'
    )
    if (-not $publicKeyMatch.Success) {
        throw 'Não foi possível extrair a chave pública incorporada em UpdateManager.cs.'
    }

    $expectedPublicKeyPem = $publicKeyMatch.Groups['pem'].Value.Trim()
    $privateRsa = [System.Security.Cryptography.RSA]::Create()
    $publicRsa = [System.Security.Cryptography.RSA]::Create()
    try {
        $privateRsa.ImportFromPem($privateKeyPem)
        $publicRsa.ImportFromPem($expectedPublicKeyPem)

        $derivedPublicKey = [Convert]::ToBase64String($privateRsa.ExportSubjectPublicKeyInfo())
        $expectedPublicKey = [Convert]::ToBase64String($publicRsa.ExportSubjectPublicKeyInfo())
        if ($derivedPublicKey -cne $expectedPublicKey) {
            throw 'A chave privada do secret não corresponde à chave pública incorporada no atualizador. Release cancelada.'
        }

        $checksumBytes = [System.IO.File]::ReadAllBytes($ChecksumPath)
        $signatureBytes = $privateRsa.SignData(
            $checksumBytes,
            [System.Security.Cryptography.HashAlgorithmName]::SHA256,
            [System.Security.Cryptography.RSASignaturePadding]::Pss
        )
        if (-not $publicRsa.VerifyData(
            $checksumBytes,
            $signatureBytes,
            [System.Security.Cryptography.HashAlgorithmName]::SHA256,
            [System.Security.Cryptography.RSASignaturePadding]::Pss
        )) {
            throw 'A assinatura RSA-PSS gerada não passou na verificação com a chave pública incorporada.'
        }

        [System.IO.File]::WriteAllBytes($SignaturePath, $signatureBytes)
        Write-Host 'Manifesto SHA256SUMS.txt assinado e validado com a chave pública do atualizador.' -ForegroundColor Green
    }
    finally {
        $privateRsa.Dispose()
        $publicRsa.Dispose()
    }
}
finally {
    [Environment]::SetEnvironmentVariable($environmentVariable, $null)
    $privateKeyPem = $null
}
