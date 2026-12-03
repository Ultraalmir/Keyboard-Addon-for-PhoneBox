# Architecture

## Comportamento da candidata 1.5.5

O painel mantém a trava de manutenção durante a preparação. Em caso de falha antes da inicialização do helper, o painel libera a trava. Cada download possui prazo de cinco minutos que também abrange a leitura do corpo. A versão publicada dos dois executáveis dentro do ZIP deve coincidir integralmente com a versão da release.

O helper usa Windows PowerShell sem perfil e carrega System.Net.Http antes de consultar a saúde do novo processo. A confirmação de saúde encerra a fase reversível. Falhas de log ou de limpeza posteriores são tratadas separadamente. O helper original da 1.5.4 continua responsável pela primeira tentativa de migração daquele cliente.

O ConfigStore cria os padrões para um arquivo ausente. Se o JSON for inválido, faz uma cópia exclusiva antes de restaurar os padrões. Falhas de acesso, leitura e persistência de migrações são propagadas ao chamador.

PhoneBox Keyboard Add-on is an independent Windows companion. It does not patch, inject into, or replace PhoneBox files.

## Runtime components

- **WinForms message pump:** keeps a hidden message-only window alive. The window has no taskbar presence, main UI, or tray icon.
- **Global shortcut manager:** uses Windows `RegisterHotKey` and `WM_HOTKEY`. The hidden HWND owns every registration. HTTP worker requests are marshalled to that HWND's thread using a private window message and a concurrent work queue.
- **PhoneBox HTTP client:** sends `POST /api/goto/{page}?countdown=0` to the local PhoneBox agent. The default endpoint is `http://127.0.0.1:8765`.
- **Page discovery:** reads `GET /api/config`, then extracts enabled pages in PhoneBox order. This endpoint is used to validate direct page positions. The page list is cached for up to 10 seconds and can be force-refreshed from the settings page. This version requests the global page list (no `X-PhoneBox-Device` header); per-phone page-profile selection is not implemented.
- **Relative navigation:** on PhoneBox 0.9.31 or later, Next/Previous sends the official `POST /api/goto/next` and `POST /api/goto/prev` webhooks. The PhoneBox agent resolves the currently displayed page and stops at the first/last page; the add-on no longer keeps a local navigation cursor. Direct page requests use stable PhoneBox page IDs instead of numeric URL segments.
- **Update manager:** checks the latest stable GitHub Release and requires the signed package (`PhoneBoxKeyboardAddon-signed-win-x64.zip`), `SHA256SUMS.txt` and `SHA256SUMS.txt.sig`. It verifies the RSA-PSS/SHA-256 signature over the exact checksum-manifest bytes with the public key embedded in the application, then checks the package SHA-256. Asset downloads are limited by size, redirects are followed only over HTTPS to the allowlisted GitHub asset hosts, and the ZIP is rejected for unexpected paths, duplicate entries, excess file/expanded sizes, missing/extra files or mismatched internal manifest hashes. After validation, an embedded PowerShell helper confirms the exact per-user install path and rejects a reparse-point destination, waits for the running process to exit, stages both executables and checks each `ProductVersion`, then replaces the application and launcher with backups. It starts the new application and requires `/health` to report the expected version; startup/replacement failures trigger rollback. The v1.5.4 helper has a known cleanup-order edge case after health succeeds: backup deletion is still in the rollback `try` path, so a failure deleting the second backup after the first was removed can enter rollback without both backups. See the audit notes in `docs/TEST-PLAN.md`; fix this before the next release.
- **Local settings server:** serves the embedded HTML/CSS/assets and JSON API on IPv4 loopback only. The listener tries ports 47831 through 47851, handles at most 16 clients concurrently, limits request headers to 16 KiB and bodies to 64 KiB, and applies a 10-second request-read timeout. It rejects duplicate headers, `Transfer-Encoding` and `Expect`. The settings document receives a cryptographically random 256-bit per-process session token; every `/api/` request must return that token in `X-PhoneBox-Token`, compared in constant time. Requests must use the exact loopback `Host`; a supplied `Origin` must match. Fetch Metadata permits same-origin requests, or `Sec-Fetch-Site: none` only for a top-level `GET` navigation to `/` or `/settings`. POST API requests must use `Content-Type: application/json`. The read-only `/health` endpoint is exempt from the session token so the updater can confirm the new process and version. During shortcut capture, the server temporarily unregisters global shortcuts so the browser can receive key events; a 60-second server-side lease restores them if the settings page closes unexpectedly.
- **Configuration store:** persists JSON under `%APPDATA%\PhoneBoxKeyboardAddon`. Older schemas are normalized/migrated while preserving existing page 1–7 bindings, adding slots 8–10 and Next/Previous, and keeping tray visibility off by default. Logs are stored under `%LOCALAPPDATA%\PhoneBoxKeyboardAddon\Logs`.
- **Startup integration:** an optional per-user `.lnk` in the Windows Startup folder starts the hidden executable. No administrator rights or Run registry key is needed.
- **Single-instance guard:** a session-local named mutex prevents duplicate background processes. A second `--settings` invocation opens the existing local settings page.
- **Optional tray icon:** `TrayIconController` uses the custom multi-size `Web/phonebox-keyboard.ico` asset for the Windows executable and notification area. Visibility is controlled by `ShowTrayIcon` without restarting the add-on.
- **In-panel uninstaller:** the local API validates that the running executable is the per-user installed binary, then starts a hidden CMD cleanup helper. The helper waits for the add-on process to exit before deleting the install directory and shortcuts. Settings and logs are preserved unless the user explicitly chooses to remove them.

## Hotkey model

The add-on supports up to 12 actions:

- Ten direct page slots (positions 1–10), each independently configurable and activatable.
- One configurable Next page action.
- One configurable Previous page action.

The default direct bindings preserve the previous seven shortcuts: `Ctrl + Numpad 1` through `Ctrl + Numpad 7`. Slots 8–10 start disabled (`Ctrl + Numpad 8`, `Ctrl + Numpad 9`, `Ctrl + Numpad 0`). Relative navigation starts enabled with `Ctrl + Numpad +` and `Ctrl + Numpad -`.

All active combinations are checked for duplicates before saving. Windows reports conflicts when another application already owns a combination. At least one modifier (Ctrl, Alt, Shift, or Win) is required.

## Next/Previous navigation

PhoneBox 0.9.31 owns relative navigation. The add-on does not calculate a destination or maintain a local cursor. It sends `POST /api/goto/next` or `POST /api/goto/prev`; PhoneBox resolves the page currently displayed on the connected phone and stops at the first/last page. This avoids stale state when the user navigates manually or through PhoneBox rules.

## Data flow

1. Windows detects a modifier + key combination registered through `RegisterHotKey`.
2. Windows delivers `WM_HOTKEY` to the add-on's hidden message-only window.
3. Direct actions read the enabled page list (10-second cache), select a fixed one-based position, and send `POST /api/goto/{page}?countdown=0` using the stable page ID.
4. Next/Previous sends the official `POST /api/goto/next` or `POST /api/goto/prev` webhook.
5. PhoneBox resolves the currently displayed page and emits the navigation event to the connected device.

## Security boundaries

- The settings server binds to `IPAddress.Loopback`, never to `IPAddress.Any`.
- The local settings API requires a random per-process session token for every `/api/` route, in addition to the expected `Host`, matching `Origin` when supplied, and Fetch Metadata checks. The token is injected into the settings HTML; it is a browser/session boundary, not Windows-user or OS-process authentication.
- The PhoneBox destination is restricted to loopback HTTP. The HTTP client disables proxy use and redirects and calls only fixed endpoints.
- No cloud account, telemetry, or remote command endpoint is added. The only external requests are GitHub Releases metadata and signed-package downloads used by the update feature. Software already running as the same Windows user may be able to inspect the settings page or process and obtain/use the token; the add-on does not claim isolation from malicious same-user processes.
- The process runs as the signed-in user and does not request elevation.

## Update compatibility

The add-on is installed separately under `%LOCALAPPDATA%\Programs\PhoneBoxKeyboardAddon`. Settings and logs remain outside the install directory and are schema-migrated independently, so updating PhoneBox or the add-on does not require patching PhoneBox files. Direct page shortcuts depend on PhoneBox exposing `/api/config` and `/api/goto/{page}`; relative navigation requires PhoneBox 0.9.31 or later and its `/api/goto/next` and `/api/goto/prev` webhooks.


## Ícone personalizado e desinstalação (v1.3.0)

`TrayIconController` é criado pelo `AddonApplicationContext`. A preferência `ShowTrayIcon` é persistida em `settings.json`; o padrão é `false`. A interface HTML envia a preferência pelo endpoint local `/api/config`. O servidor despacha a aplicação da preferência para a thread proprietária da janela WinForms, e só então alterna `NotifyIcon.Visible`. O menu da bandeja permite abrir o painel, ativar/desativar atalhos globais e encerrar o complemento. Quando a preferência está desligada, o processo permanece oculto e o painel continua acessível pelo launcher `Abrir-Configuracoes.exe`, um executável autocontido com o mesmo ícone do aplicativo. Ele abre o executável em `%LOCALAPPDATA%\Programs\PhoneBoxKeyboardAddon` com o argumento `--settings`. Durante a instalação, `Abrir-Configuracoes.exe` também é copiado para essa pasta, mantendo o acesso ao painel mesmo após a remoção da pasta temporária de extração do ZIP.

A desinstalação pelo painel agenda um helper CMD em `%TEMP%`, espera o processo principal encerrar e remove a instalação e os atalhos do Windows. O caminho da pasta de extração só é registrado pelo instalador quando a estrutura corresponde a um pacote oficial plano e contém um marcador específico. A remoção dessa pasta exige uma segunda opção explícita, valida novamente o marcador e o manifesto com os hashes SHA-256, exige correspondência exata dos arquivos, e rejeita arquivos extras/alterados, diretórios de repositório, raízes protegidas e junctions. O helper oculto repete a validação depois que o aplicativo encerra e imediatamente antes da exclusão. A atualização incremental não altera nem infere a pasta de extração original. Para registrar uma pasta antiga da 1.5.2, o usuário deve extrair o ZIP 1.5.3 sobre essa mesma pasta e executar `install.ps1` ali; se extrair em outro local, a pasta antiga não será conhecida e deverá ser removida manualmente.

## Assets do painel

A interface fonte está em `src/PhoneBoxKeyboardAddon/Web/settings.html` e o CSS separado em `src/PhoneBoxKeyboardAddon/Web/settings.css`. Ambos são recursos incorporados ao executável e servidos exclusivamente pelo servidor loopback (`/` e `/settings.css`). Portanto, alterações visuais no repositório passam a valer depois de compilar/publicar novamente o executável.


The status endpoint includes explicit `registeredCount`, `enabledRegistrationCount` and `actionCount` fields. The settings page uses these authoritative totals instead of relying on client-side enumeration of registration-record property names.


## Release 1.5.4 security transition

The 1.5.4 release is the one-time compatibility bridge for the previous SHA-256-only updater. It publishes the same ZIP bytes under two names: the legacy `PhoneBoxKeyboardAddon-win-x64.zip` name for older clients, and `PhoneBoxKeyboardAddon-signed-win-x64.zip` for clients that understand signature verification. The signed `SHA256SUMS.txt` includes both ZIP names. An older 1.5.3 client validates only the matching SHA-256 entry and does not authenticate the manifest signature; the security level of that first transition therefore remains limited by the old client. Once 1.5.4 is installed, subsequent updates require the signed ZIP, complete checksum manifest and RSA-PSS signature. Releases from 1.5.5 onward must not publish the legacy alias.

The settings-page token is created when the local server instance starts and is embedded into the HTML response. It is intentionally not used by `/health`, which returns only `running` and the application version for the updater's startup handshake. The health route is not a general status API and must not expose settings, file paths, logs, or other user data.
