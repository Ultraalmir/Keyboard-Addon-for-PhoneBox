using System.Diagnostics;
using System.IO.Compression;
using System.Net.Http.Headers;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace PhoneBoxKeyboardAddon;

internal sealed class UpdateManager
{
    private const string Repository = "Ultraalmir/Keyboard-Addon-for-PhoneBox";
    private const string PackageName = "PhoneBoxKeyboardAddon-signed-win-x64.zip";
    private const string ChecksumsName = "SHA256SUMS.txt";
    private const string SignatureName = "SHA256SUMS.txt.sig";
    private const long MaxPackageBytes = 150L * 1024 * 1024;
    private const long MaxChecksumBytes = 1024 * 1024;
    private const long MaxSignatureBytes = 16 * 1024;
    private const string UpdatePublicKeyPem = """
-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEApg85QMJWeje+ACt6eSFN
SoInEJVyt0NFrfHOfRAr3ovpf/6Sw+3PVFqKGKs3oIbD+nYAOm7Ig7mR/mIQhsuq
kIJ0R/JBOtphGWGpgt1loJPLLGAOEU4UnG+TGrKxaOSv+jef/5241PLIVajxIeBd
TkpXoFLwsafx2iwU4ZC+Q2N98Go0ZY+wYR+nxfAY3p44n4lfacNxbj1YvnsRH4AZ
aT0HOB4PsJu3RbG8Af+Ab4B18CdZfNuSZePL4Sw2BWHk9LwaP/3aH1ZCIO5k1MPq
Kevtgio4K7j5tSH/Md0uK8a1G33N0wcfPuqBfEBL/dw3M2i2WCU+1eMbOU/pnh5H
OHYNx7YZqFrOxJ8r50KIaxh89nEgPaHvJzxyfnKN0HTHcPZ4NPYQ6PVxEHrIPMTM
zaLUg3wGKrOHUY/PRWcy0w6xYxqycKnA+kensBDmJBLsCRL+evEY+8gAere6tLrK
zyHuyE1q5GoHk7dYRU1vI4LyihG+vA0mKpTkdVG5uj8hAgMBAAE=
-----END PUBLIC KEY-----
""";
    private static readonly HttpClient Http = CreateHttpClient();

    internal async Task<UpdateCheckResult> CheckAsync()
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get,
                $"https://api.github.com/repos/{Repository}/releases/latest");
            using var response = await Http.SendAsync(request);
            response.EnsureSuccessStatusCode();
            using var json = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync());
            var root = json.RootElement;
            var tag = root.GetProperty("tag_name").GetString() ?? "";
            var releaseUrl = root.GetProperty("html_url").GetString() ?? $"https://github.com/{Repository}/releases";
            if (!IsTrustedReleaseUrl(releaseUrl))
                releaseUrl = $"https://github.com/{Repository}/releases";
            var notes = root.TryGetProperty("body", out var body) ? body.GetString() ?? "" : "";
            var prerelease = root.TryGetProperty("prerelease", out var pre) && pre.GetBoolean();
            if (prerelease) return new(true, ProductInfo.Version, ProductInfo.Version, false, releaseUrl, notes, null, IsInstalledInstance());
            if (!TryParseReleaseTag(tag, out var latest)
                || !Version.TryParse(ProductInfo.Version, out var current))
                return new(false, ProductInfo.Version, "", false, releaseUrl, "", "A versão publicada possui uma identificação inválida.", false);

            string? packageUrl = null, checksumUrl = null, signatureUrl = null;
            if (root.TryGetProperty("assets", out var assets))
            {
                foreach (var asset in assets.EnumerateArray())
                {
                    var name = asset.GetProperty("name").GetString();
                    var url = asset.GetProperty("browser_download_url").GetString();
                    if (name == PackageName) packageUrl = url;
                    if (name == ChecksumsName) checksumUrl = url;
                    if (name == SignatureName) signatureUrl = url;
                }
            }

            var available = latest > current;
            if (available && (string.IsNullOrWhiteSpace(packageUrl) || string.IsNullOrWhiteSpace(checksumUrl)
                || string.IsNullOrWhiteSpace(signatureUrl)
                || !IsTrustedAssetUrl(packageUrl) || !IsTrustedAssetUrl(checksumUrl)
                || !IsTrustedAssetUrl(signatureUrl)))
                return new(false, ProductInfo.Version, tag, false, releaseUrl, notes,
                    "A release não contém o pacote, checksum e assinatura digital oficiais esperados.", false);

            return new(true, ProductInfo.Version, tag, available, releaseUrl, notes, null,
                IsInstalledInstance(), packageUrl, checksumUrl, signatureUrl);
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException or InvalidOperationException or KeyNotFoundException)
        {
            AddonLog.Warn($"Não foi possível verificar atualizações: {ex.Message}");
            return new(false, ProductInfo.Version, "", false,
                $"https://github.com/{Repository}/releases", "", "Não foi possível consultar as versões no GitHub.", false);
        }
    }

    internal async Task<(bool Success, string Message)> PrepareAndLaunchAsync()
    {
        var check = await CheckAsync();
        if (!check.Success) return (false, check.Error ?? "Não foi possível verificar a atualização.");
        if (!check.UpdateAvailable) return (false, "O complemento já está na versão mais recente.");
        if (!check.CanAutoUpdate)
            return (false, "A atualização automática requer a instalação na pasta padrão do usuário. Execute o instalador da release para corrigir esta instalação.");

        var tempDir = Path.Combine(Path.GetTempPath(), "PhoneBoxKeyboardAddon-Update-" + Guid.NewGuid().ToString("N"));
        try
        {
            Directory.CreateDirectory(tempDir);
            var packagePath = Path.Combine(tempDir, PackageName);
            var checksumPath = Path.Combine(tempDir, ChecksumsName);
            var signaturePath = Path.Combine(tempDir, SignatureName);
            await DownloadAsync(check.PackageUrl!, packagePath, MaxPackageBytes);
            await DownloadAsync(check.ChecksumUrl!, checksumPath, MaxChecksumBytes);
            await DownloadAsync(check.SignatureUrl!, signaturePath, MaxSignatureBytes);

            var checksumBytes = await File.ReadAllBytesAsync(checksumPath);
            var signatureBytes = await File.ReadAllBytesAsync(signaturePath);
            if (!VerifyChecksumSignature(checksumBytes, signatureBytes))
                throw new CryptographicException("A assinatura digital do arquivo de checksums é inválida.");

            var expectedHash = ReadExpectedHash(Encoding.UTF8.GetString(checksumBytes));
            await using (var file = File.OpenRead(packagePath))
            {
                var actualHash = Convert.ToHexString(await SHA256.HashDataAsync(file)).ToLowerInvariant();
                if (!CryptographicOperations.FixedTimeEquals(
                    System.Text.Encoding.ASCII.GetBytes(expectedHash),
                    System.Text.Encoding.ASCII.GetBytes(actualHash)))
                    throw new InvalidDataException("O SHA-256 do pacote não corresponde ao checksum publicado.");
            }

            ValidatePackageArchive(packagePath);

            var helper = Assembly.GetExecutingAssembly().GetManifestResourceStream("PhoneBoxKeyboardAddon.UpdateHelper.ps1")
                ?? throw new InvalidOperationException("O helper de atualização não foi incorporado.");
            var helperPath = Path.Combine(tempDir, "UpdateHelper.ps1");
            await using (var output = File.Create(helperPath)) await helper.CopyToAsync(output);

            var powershell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(powershell)) powershell = "powershell.exe";
            var start = new ProcessStartInfo(powershell)
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                WorkingDirectory = tempDir
            };
            foreach (var argument in new[]
            {
                "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", helperPath,
                "-PackagePath", packagePath, "-InstallDirectory", AddonPaths.InstallDirectory,
                "-ParentPid", Environment.ProcessId.ToString(System.Globalization.CultureInfo.InvariantCulture),
                "-Version", NormalizeReleaseTag(check.LatestVersion), "-ExpectedSha256", expectedHash
            })
                start.ArgumentList.Add(argument);
            if (Process.Start(start) is null)
                throw new InvalidOperationException("Não foi possível iniciar o atualizador.");
            AddonLog.Info($"Atualização {check.LatestVersion} preparada; helper iniciado.");
            return (true, "Atualização preparada. O complemento será fechado, atualizado e reiniciado automaticamente.");
        }
        catch (Exception ex)
        {
            AddonLog.Error("Falha ao preparar a atualização automática.", ex);
            try { Directory.Delete(tempDir, recursive: true); } catch { }
            return (false, ex.Message);
        }
    }

    internal static bool VerifyChecksumSignature(byte[] checksumContent, byte[] signature)
    {
        try
        {
            using var rsa = RSA.Create();
            rsa.ImportFromPem(UpdatePublicKeyPem);
            return rsa.VerifyData(checksumContent, signature, HashAlgorithmName.SHA256, RSASignaturePadding.Pss);
        }
        catch (CryptographicException) { return false; }
        catch (ArgumentException) { return false; }
    }

    private static bool TryParseReleaseTag(string tag, out Version version)
    {
        version = new Version(0, 0, 0);
        var normalized = NormalizeReleaseTag(tag);
        var parts = normalized.Split('.');
        if (parts.Length != 3 || parts.Any(part => part.Length == 0 || part.Any(character => !char.IsAsciiDigit(character))))
            return false;
        if (!Version.TryParse(normalized, out var parsed) || parsed is null) return false;
        version = parsed;
        return true;
    }

    private static string NormalizeReleaseTag(string tag) =>
        tag.StartsWith("v", StringComparison.OrdinalIgnoreCase) ? tag[1..] : tag;

    private static void ValidatePackageArchive(string packagePath)
    {
        using var archive = ZipFile.OpenRead(packagePath);
        if (archive.Entries.Count is < 2 or > 100)
            throw new InvalidDataException("O ZIP possui uma quantidade inesperada de arquivos.");

        var entryMap = new Dictionary<string, ZipArchiveEntry>(StringComparer.OrdinalIgnoreCase);
        long totalExpandedBytes = 0;
        foreach (var entry in archive.Entries)
        {
            var name = entry.FullName;
            if (string.IsNullOrWhiteSpace(name) || name != entry.Name
                || name.Contains('/') || name.Contains('\\') || name.Contains(':')
                || name is "." or "..")
                throw new InvalidDataException($"O ZIP contém um caminho não permitido: {name}.");
            if (!entryMap.TryAdd(name, entry))
                throw new InvalidDataException($"O ZIP contém uma entrada duplicada: {name}.");
            if (entry.Length > 200L * 1024 * 1024)
                throw new InvalidDataException($"O arquivo {name} excede o tamanho permitido.");
            totalExpandedBytes += entry.Length;
            if (totalExpandedBytes > 400L * 1024 * 1024)
                throw new InvalidDataException("O conteúdo descompactado do ZIP excede o limite permitido.");
        }

        if (!entryMap.TryGetValue("PhoneBoxKeyboardAddon.exe", out var app) || app.Length < 100_000)
            throw new InvalidDataException("O pacote não contém o executável principal esperado.");
        if (!entryMap.TryGetValue("Abrir-Configuracoes.exe", out var launcher) || launcher.Length < 100_000)
            throw new InvalidDataException("O pacote não contém o launcher de configurações esperado.");
        if (!entryMap.TryGetValue("PhoneBoxPackage.manifest", out var manifestEntry)
            || manifestEntry.Length is < 100 or > 1024 * 1024)
            throw new InvalidDataException("O pacote não contém um manifesto de inventário válido.");

        using var manifestStream = manifestEntry.Open();
        using var manifestReader = new StreamReader(manifestStream, Encoding.UTF8);
        using var document = JsonDocument.Parse(manifestReader.ReadToEnd());
        var root = document.RootElement;
        if (root.ValueKind != JsonValueKind.Object
            || !root.TryGetProperty("format", out var format)
            || format.GetString() != "PhoneBoxKeyboardAddonPackageManifest:v1"
            || !root.TryGetProperty("files", out var files)
            || files.ValueKind != JsonValueKind.Array)
            throw new InvalidDataException("O manifesto interno do pacote possui formato inválido.");

        var expectedNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var requiredNames = new HashSet<string>(
            ["PhoneBoxKeyboardAddon.exe", "Abrir-Configuracoes.exe", "install.ps1", "uninstall.ps1", "README.md", "LICENSE"],
            StringComparer.OrdinalIgnoreCase);
        foreach (var item in files.EnumerateArray())
        {
            if (item.ValueKind != JsonValueKind.Object
                || !item.TryGetProperty("name", out var nameElement)
                || !item.TryGetProperty("sha256", out var hashElement)
                || nameElement.ValueKind != JsonValueKind.String
                || hashElement.ValueKind != JsonValueKind.String)
                throw new InvalidDataException("O manifesto contém uma entrada incompleta.");

            var name = nameElement.GetString() ?? "";
            var expectedHash = hashElement.GetString() ?? "";
            if (string.IsNullOrWhiteSpace(name) || name is "." or ".."
                || name != Path.GetFileName(name) || name.Contains('/') || name.Contains('\\')
                || name.Contains(':') || name.Equals("PhoneBoxPackage.manifest", StringComparison.OrdinalIgnoreCase)
                || expectedHash.Length != 64 || expectedHash.Any(character => !Uri.IsHexDigit(character))
                || !expectedNames.Add(name))
                throw new InvalidDataException($"O manifesto contém um nome, hash ou duplicidade inválida: {name}.");

            if (!entryMap.TryGetValue(name, out var entry))
                throw new InvalidDataException($"O manifesto lista um arquivo ausente no ZIP: {name}.");
            using var entryStream = entry.Open();
            var actualHash = Convert.ToHexString(SHA256.HashData(entryStream)).ToLowerInvariant();
            if (!actualHash.Equals(expectedHash, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException($"O SHA-256 interno não corresponde para {name}.");
            requiredNames.Remove(name);
        }

        if (requiredNames.Count != 0)
            throw new InvalidDataException("O manifesto não contém todos os arquivos obrigatórios do pacote.");
        if (entryMap.Count != expectedNames.Count + 1)
            throw new InvalidDataException("O ZIP contém arquivos extras ou não listados no manifesto.");
        foreach (var entryName in entryMap.Keys)
        {
            if (!entryName.Equals("PhoneBoxPackage.manifest", StringComparison.OrdinalIgnoreCase)
                && !expectedNames.Contains(entryName))
                throw new InvalidDataException($"O ZIP contém uma entrada não prevista: {entryName}.");
        }
    }

    private static bool IsTrustedAssetRedirect(Uri uri)
    {
        if (uri.Scheme != Uri.UriSchemeHttps || !uri.IsDefaultPort || !string.IsNullOrEmpty(uri.UserInfo))
            return false;

        var host = uri.Host;
        return host.Equals("github.com", StringComparison.OrdinalIgnoreCase)
            || host.Equals("release-assets.githubusercontent.com", StringComparison.OrdinalIgnoreCase)
            || host.Equals("objects.githubusercontent.com", StringComparison.OrdinalIgnoreCase)
            || host.Equals("github-releases.githubusercontent.com", StringComparison.OrdinalIgnoreCase)
            || host.EndsWith(".githubusercontent.com", StringComparison.OrdinalIgnoreCase);
    }

    private static async Task<HttpResponseMessage> SendAssetRequestAsync(string url, CancellationToken cancellationToken)
    {
        if (!IsTrustedAssetUrl(url))
            throw new InvalidDataException("A URL inicial do asset não pertence à release oficial.");

        var current = new Uri(url);
        for (var redirectCount = 0; redirectCount <= 5; redirectCount++)
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, current);
            var response = await Http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
            if (response.StatusCode is System.Net.HttpStatusCode.MovedPermanently
                or System.Net.HttpStatusCode.Redirect
                or System.Net.HttpStatusCode.RedirectMethod
                or System.Net.HttpStatusCode.TemporaryRedirect
                or System.Net.HttpStatusCode.PermanentRedirect)
            {
                var location = response.Headers.Location;
                response.Dispose();
                if (location is null || redirectCount == 5)
                    throw new InvalidDataException("A cadeia de redirecionamento do asset é inválida ou longa demais.");
                var next = location.IsAbsoluteUri ? location : new Uri(current, location);
                if (!IsTrustedAssetRedirect(next))
                    throw new InvalidDataException("O download tentou redirecionar para um domínio não confiável.");
                current = next;
                continue;
            }

            return response;
        }

        throw new InvalidDataException("Não foi possível concluir o redirecionamento do asset.");
    }

    private static bool IsTrustedReleaseUrl(string value)
    {
        return Uri.TryCreate(value, UriKind.Absolute, out var uri)
            && uri.Scheme == Uri.UriSchemeHttps
            && uri.Host.Equals("github.com", StringComparison.OrdinalIgnoreCase)
            && uri.AbsolutePath.StartsWith($"/{Repository}/releases/", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsTrustedAssetUrl(string value)
    {
        return Uri.TryCreate(value, UriKind.Absolute, out var uri)
            && uri.Scheme == Uri.UriSchemeHttps
            && uri.IsDefaultPort
            && string.IsNullOrEmpty(uri.UserInfo)
            && uri.Host.Equals("github.com", StringComparison.OrdinalIgnoreCase)
            && uri.AbsolutePath.StartsWith($"/{Repository}/releases/download/", StringComparison.OrdinalIgnoreCase);
    }

    private bool IsInstalledInstance()
    {
        try
        {
            return string.Equals(Path.GetFullPath(Program.ExecutablePath),
                Path.GetFullPath(AddonPaths.InstalledExecutable), StringComparison.OrdinalIgnoreCase);
        }
        catch { return false; }
    }

    private static async Task DownloadAsync(string url, string path, long maximumBytes)
    {
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(5));
        var token = deadline.Token;
        using var response = await SendAssetRequestAsync(url, token);
        response.EnsureSuccessStatusCode();
        if (response.Content.Headers.ContentLength is long declaredLength && declaredLength > maximumBytes)
            throw new InvalidDataException("O asset remoto excede o tamanho máximo permitido.");

        await using var source = await response.Content.ReadAsStreamAsync(token);
        await using var target = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        await CopyDownloadAsync(source, target, maximumBytes, token);
    }

    internal static async Task CopyDownloadAsync(Stream source, Stream target, long maximumBytes, CancellationToken token)
    {
        var buffer = new byte[81920];
        long totalBytes = 0;
        while (true)
        {
            var read = await source.ReadAsync(buffer.AsMemory(), token);
            if (read == 0) break;
            totalBytes += read;
            if (totalBytes > maximumBytes)
                throw new InvalidDataException("O asset remoto excedeu o tamanho máximo permitido durante o download.");
            await target.WriteAsync(buffer.AsMemory(0, read), token);
        }
    }

    internal static string ReadExpectedHash(string text)
    {
        var matches = new List<string>();
        foreach (var line in text.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            var parts = line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length >= 2 && parts[^1].TrimStart('*').Equals(PackageName, StringComparison.OrdinalIgnoreCase)
                && parts[0].Length == 64 && parts[0].All(Uri.IsHexDigit))
                matches.Add(parts[0].ToLowerInvariant());
        }
        if (matches.Count != 1)
            throw new InvalidDataException("O arquivo SHA256SUMS.txt deve conter exatamente um checksum válido para o pacote esperado.");
        return matches[0];
    }

    private static HttpClient CreateHttpClient()
    {
        var handler = new HttpClientHandler { AllowAutoRedirect = false };
        var client = new HttpClient(handler) { Timeout = TimeSpan.FromMinutes(5) };
        client.DefaultRequestHeaders.UserAgent.Add(new ProductInfoHeaderValue("PhoneBoxKeyboardAddon", ProductInfo.Version));
        client.DefaultRequestHeaders.Accept.Add(new MediaTypeWithQualityHeaderValue("application/vnd.github+json"));
        return client;
    }
}

internal sealed record UpdateCheckResult(
    bool Success, string CurrentVersion, string LatestVersion, bool UpdateAvailable,
    string ReleaseUrl, string Notes, string? Error, bool CanAutoUpdate,
    string? PackageUrl = null, string? ChecksumUrl = null, string? SignatureUrl = null);
