## [1.6.0] - Em preparação

- O painel reserva cada página para um atalho, sinaliza duplicatas existentes e agrupa Capturar e Remover. O botão de adicionar usa o cursor padrão quando desativado.
- As caixas de seleção de Preferências mantêm o mesmo tamanho quando o texto ocupa várias linhas.
- Sete atalhos iniciais, adição por ID de página e remoção no painel. Configurações existentes preservam a navegação por posição.
- Launcher nativo compatível com o atualizador da 1.5.5. Para compilar, instale MinGW-w64 x64 (gcc e windres) além do SDK .NET 10.

## [Unreleased]

## [1.5.5] - 2026-12-02

- O pacote exige ProductVersion idêntico à versão da release em ambos os executáveis.
- O atualizador carrega System.Net.Http no Windows PowerShell, limita o tempo de download e separa confirmação de saúde, rollback e limpeza.
- Erros de acesso às preferências preservam o arquivo original. JSON inválido exige backup antes da recuperação.
- O instalador verifica o pacote antes de copiar e os scripts encerram somente a instância no caminho instalado.
- O CI valida o ZIP em Windows PowerShell. A migração da 1.5.4 pelo instalador preserva a configuração existente.

## [1.5.4] - 2026-11-30

### Segurança
- Endurecido o servidor HTTP local com token de sessão por execução, validação de origem, limites de conexões e tempo de leitura, além de parsing mais estrito das requisições.
- Atualizações automáticas passam a exigir assinatura RSA-PSS/SHA-256 do manifesto de checksums, com chave pública incorporada ao aplicativo. O workflow deriva a chave pública do segredo privado e exige correspondência com a chave incorporada antes de assinar. O download também valida limites, redirecionamentos, inventário do ZIP e hashes internos.

### Atualização
- Adicionada ponte de migração de uma única versão: o pacote 1.5.4 é publicado com o nome legado e o novo nome assinado, com conteúdo idêntico, permitindo que instalações 1.5.3 usem seu verificador SHA-256 atual para chegar automaticamente à primeira versão com assinatura digital.
- A compatibilidade com o pacote legado é limitada à release 1.5.4. A partir da 1.5.5, somente o pacote verificado por assinatura digital será publicado e aceito.

### Confiabilidade
- O atualizador valida a pasta de instalação, os executáveis preparados e a inicialização da nova versão antes de remover backups; em caso de falha, restaura os arquivos anteriores.
- Evitadas operações duplicadas de atualização, encerramento e desinstalação.

## [1.5.3] - 2026-11-27

### Adicionado
- Launcher `Abrir-Configuracoes.exe` autocontido, com o ícone do PhoneBox Keyboard incorporado, para abrir o painel da instalação padrão. O instalador também copia o launcher para a pasta do aplicativo, preservando o acesso às configurações quando a pasta de extração for removida. O atualizador das próximas versões também substitui o launcher com backup e rollback.
- Opção explícita no painel para remover também a pasta extraída do pacote oficial, com manifesto de inventário e hashes SHA-256, verificação de marcador/estrutura, caminhos protegidos e bloqueio de arquivos extras, pastas aninhadas e junctions. O helper oculto repete a validação imediatamente antes da exclusão.
- Registro do local do pacote durante a instalação oficial, sem registrar instalações de desenvolvimento. Ao atualizar sobre a pasta extraída oficial da 1.5.2, o instalador remove o BAT antigo somente se o hash corresponder exatamente ao arquivo original; cópias modificadas são preservadas e bloqueiam a remoção automática da pasta.

### Corrigido
- Corrigida a validação do inventário do pacote no PowerShell: a comparação de `HashSet` agora é construída item a item, evitando falha de vinculação de sobrecarga ao receber `Object[]`; o erro deixa de ser engolido silenciosamente e passa a gerar aviso. A correção foi aplicada ao instalador, desinstalador manual e helper oculto.
- Desinstalação remove a pasta local de logs inteira quando o usuário escolhe apagar os dados, evitando deixar diretórios vazios.
- A remoção da pasta de instalação agora é executada por um helper PowerShell temporário fora da pasta-alvo, com caminho fixo validado, rejeição de junctions/symlinks, até seis tentativas e registro do erro real. O desinstalador só registra sucesso quando o diretório realmente deixa de existir.
- Scripts locais, CI e Release passam a usar o mesmo fluxo de publicação/empacotamento e o manifesto `SHA256SUMS.txt` esperado pelo atualizador.
- CI e Release validam a consistência das versões do aplicativo, do launcher e de `ProductInfo.Version`; a validação PowerShell também cobre todos os helpers incorporados. O empacotador rejeita binários desatualizados e valida o inventário e os hashes internos do ZIP antes de gerar o manifesto externo.
- Atualizadas as instruções de instalação, lançamento e desinstalação para o novo launcher.

## [1.5.2] - 2026-11-27

### Corrigido
- Corrigido o empacotamento local e dos workflows CI/Release, incluindo o launcher `Abrir-Configuracoes.bat` no ZIP.
- Removidos os atalhos do Menu Iniciar; o acesso ao painel é feito pelo launcher incluído na pasta extraída.
- Atualizadas as instruções e mensagens que ainda mencionavam o Menu Iniciar ou a navegação relativa antiga.
- Corrigido erro de sintaxe JavaScript no texto em inglês do site.
- Adicionada notificação na área de notificação do Windows após atualização automática bem-sucedida ou com falha; a notificação aparece uma única vez e a versão anterior é reiniciada em caso de falha.

## [1.5.1] - 2026-11-26

### Documentation
- Clarify that upgrades from 1.4.0 require one manual installation of 1.5.0 before in-app updates are available.
- Align version references and maintainer instructions with the 1.5.1 release candidate.
- Document the status-card counters separately from tray-icon behavior.

## [1.5.0] - 2026-11-26

### Added
- Added a GitHub Releases update checker to the local settings panel, with installed/latest version details and a direct release link.
- Added an assisted in-app updater that downloads the official release package, verifies its SHA-256 checksum, backs up the installed executable, replaces only that executable, and restarts the add-on.
- Added rollback to the previous executable if the update helper encounters a replacement failure.

### Changed
- Switched Next/Previous to PhoneBox 0.9.31 native `POST /api/goto/next` and `POST /api/goto/prev` webhooks.
- Removed the add-on-maintained relative navigation cursor; PhoneBox now resolves the currently displayed page and stops at the first/last page.
- Kept user settings and logs outside the installation directory so incremental executable updates preserve them.
- Bumped the application version to 1.5.0.

### Compatibility
- PhoneBox 0.9.31 or later is required for native Next/Previous navigation. Direct page shortcuts continue using the existing `/api/config` and `/api/goto/{page}` endpoints.

### Documentation
- Clarify .NET 10 Windows compatibility in both user guides and the project website; Windows 10 is limited to Enterprise/LTSC releases that remain within Microsoft's support lifecycle and are supported by .NET 10.
- Move maintainer-only build, self-test, packaging, Git and release commands from the user-facing READMEs into `docs/PUBLISHING.md`.
- Correct the test plan to describe migration from legacy schema v1 and schema v2 settings into schema v3.

### Accessibility
- Localize project website ARIA labels with the PT-BR / English language selector.

## [1.4.0] - 2026-11-25

### Added
- Added a PT-BR / EN language selector to the settings panel.
- Persisted the selected UI language in the existing user settings file, defaulting older installs to Brazilian Portuguese.
- Translated static and dynamic UI content, including shortcut rows, capture flow, status, connection feedback, confirmations, and uninstall messages.
- Added accessibility labels and keyboard focus styling to the language selector.

### Changed
- Kept Brazilian Portuguese as the default language for new and existing installations.
- Bumped the application version to 1.4.0.

## [1.3.2] - 2026-11-26

### Added
- Added the embedded app icon as the settings page favicon (`/favicon.ico`) and browser/touch PNG icon (`/phonebox-keyboard.png`).
- Replaced the generic inline header mark with the PhoneBox Keyboard brand artwork.

### Fixed
- Added local static-asset routes so browsers can load the embedded icons from the self-contained executable without external files or network access.
- Added no-store caching for icon assets so updated artwork appears immediately after upgrading.

## [1.3.1] - 2026-11-25

### Fixed
- Fix the uninstall scheduler compile error by storing and disposing the started cleanup process instead of using a null-coalescing expression as a standalone statement.

## [1.3.0] - 2026-11-25

### Added
- Added a custom PhoneBox Keyboard icon for the Windows executable and optional notification-area icon.
- Added an in-panel uninstall action with a clear choice to preserve or permanently remove user settings and logs.
- Added a hidden cleanup helper that waits for the app to exit before deleting the installed executable, shortcuts and optional user data; no PowerShell execution-policy change is needed for in-app uninstall.

### Fixed
- Fixed the registered-shortcut status counter by publishing explicit lower-camel-case registration fields and authoritative server-side totals.
- Added uninstall availability detection so development builds do not offer to remove an installation they are not running from.

### Notes
- Uninstall preserves user settings and logs by default. User data is removed only after an explicit confirmation and checkbox selection.
- The custom app icon is embedded in the executable and used by the Windows tray icon.


## [1.2.0] - 2026-11-25

### Added
- Added an optional Windows notification-area (system tray) icon, controlled from the HTML settings panel and hidden by default.
- Added a tray context menu to open settings, toggle global shortcuts, and exit the add-on.
- Extracted the settings page stylesheet into `src/PhoneBoxKeyboardAddon/Web/settings.css` for easier layout customization.
- Added a dedicated local `/settings.css` route with no-store caching.

### Changed
- Bumped settings schema to version 3; existing users keep their prior shortcut/startup settings and tray visibility defaults to off.
- Updated status and settings UI copy to reflect the selected tray-icon mode.

### Notes
- The tray icon uses the custom PhoneBox Keyboard artwork. The tray menu is only available while the icon preference is enabled.
- The HTML and CSS are embedded in the published executable. Edit the source files and republish to apply layout changes.


## [1.1.2] - 2026-11-25

### Fixed
- Fix a compile-time `char` to `string` conversion in the display label for top-row numeric keys (`Top0`–`Top9`).
- Add self-test coverage for display labels of top-row and Numpad digit keys to prevent regression.


## [1.1.1] - 2026-11-25

### Fixed
- Send stable PhoneBox page IDs to `/api/goto` instead of relying on numeric indexes, reducing ambiguity when disabled pages exist.
- Extend the Windows self-test to exercise actual hotkey registration, suspension, and re-registration through the HWND-owning thread.
- Add a regression test for migrating the original seven-shortcut settings into ten page slots and the two relative actions.

## [1.1.0] - 2026-11-25

### Added
- Expanded direct page shortcuts from 7 to 10 configurable slots.
- Added separately configurable **Next page** and **Previous page** hotkeys.
- Added live page-list discovery through the PhoneBox public `/api/config` endpoint; navigation sends stable page IDs through `/api/goto`, while relative navigation wraps across all enabled pages, including pages beyond slot 10.
- Added a configurable navigation cursor/start position so relative navigation can be synchronized after manual navigation on the phone.
- Added tests for ten page slots, relative cursor wrapping, and collisions between direct and relative shortcuts.

### Changed
- Migrated settings schema from version 1 to version 2 while preserving existing page 1–7 bindings and adding disabled page slots 8–10.
- Default relative shortcuts are `Ctrl + Numpad +` and `Ctrl + Numpad -`.
- Page-list information is cached briefly to avoid fetching the full PhoneBox configuration on every key press.

### Fixed
- Retained the v1.0.1 thread-affinity fix: all `RegisterHotKey` and `UnregisterHotKey` calls are marshalled to the hidden window's owning thread.
- Extended validation and duplicate-hotkey detection across all 10 direct slots and both relative navigation actions.
- Commit the local Next/Previous cursor only after PhoneBox accepts the navigation request, so a failed request does not desynchronize the add-on further.
- Persist normalized/migrated settings after loading, including repaired slot lists and missing navigation bindings.
- Expanded self-tests for more-than-ten-page wraparound, all twelve active actions, null settings entries, and the owner-thread dispatcher.

### Important behavior note
- The PhoneBox public API exposes page navigation and page configuration, but does not report which page is currently visible on the phone. The add-on therefore tracks a local navigation cursor. Direct page hotkeys update it; if the user changes pages by touch, swipe, PhoneBox rules, or another controller, they should update the configured cursor/start position in the add-on panel before using Next/Previous.

## [1.0.1] - 2026-11-25

### Fixed
- Marshal hotkey registration and removal to the message-only window's owning UI thread.
- Add a thread-affinity guard so future worker-thread calls fail clearly instead of corrupting registered hotkey state.
- Serialize capture lease transitions and restore hotkeys through the same dispatcher.
- Prevent the PhoneBox HTTP client from following redirects.

### Changed
- Remove the redundant NumLock preference; Windows virtual-key mapping determines when Numpad keys produce `VK_NUMPADn`.
- Handle the `--background` startup argument explicitly.
- Expand self-tests to verify that background requests execute on the HWND-owning thread and direct worker-thread mutation is rejected.

## [1.0.0] - 2026-11-25

- First structured release of the independent Windows add-on.
- Added global, user-configurable keyboard shortcuts for PhoneBox page navigation.
- Added an embedded local HTML settings panel.
- Added global and per-shortcut enable/disable controls.
- Added silent background startup and per-user Startup-folder management.
- Added single-instance guard, local-only HTTP settings server, status endpoint, diagnostics and rotating logs.
- Added self-contained win-x64 publishing, install/uninstall scripts and GitHub Actions CI/release workflows.
