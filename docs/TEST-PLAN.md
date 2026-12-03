# Test plan

## Candidata 1.5.5

A validação local de pacote compara os dois ProductVersion dentro do ZIP com a versão de lançamento. Os self-tests exercitam leitura bloqueada e recuperação de JSON corrompido com backup. Em runners Windows descartáveis, o CI baixa o ZIP 1.5.4 de hash conhecido e testa instalação manual, rollback durante a troca do launcher, atualização com o helper corrigido e acesso TCP ao painel com token ausente, incorreto e correto.

Em 02/12/2026, duas tentativas pelo painel da 1.5.4 com a release 1.5.5 publicada substituíram os dois executáveis, falharam na criação de System.Net.Http.HttpClientHandler pelo helper antigo e restauraram a versão anterior. A instalação manual é o caminho de migração validado no CI. O helper distribuído na 1.5.5 carrega System.Net.Http explicitamente.

Para homologar, registre separadamente a preservação dos atalhos personalizados, os slots 8 a 10, a navegação após toque no celular, conflitos de teclado, login do Windows e as combinações de desinstalação. Registre a versão e o ambiente de cada execução. Confirme a versão exibida ao reabrir o painel. Em caso de falha ou retorno à 1.5.4, valide a recuperação pelo instalador do ZIP oficial.

Run the automated checks on a .NET 10-supported Windows 11 x64 release, or on a Windows 10 Enterprise/LTSC release that remains within Microsoft's support lifecycle and is supported by .NET 10:

```powershell
.\scripts\publish-windows.ps1
```

The publish script restores, builds, runs the built-in self-tests, and produces the self-contained `win-x64` application and settings launcher.

## Automated checks

The built-in self-test verifies:

- Ten direct page slots and Windows virtual-key mappings, including Numpad 0 for page 10.
- Migration of legacy v1 settings and schema v2 settings into schema v3, preserving custom page shortcuts and defaulting the newer tray-icon preference to off when it is absent.
- Hotkey registration, suspension, and re-registration through the owning window thread.
- Default Next/Previous Numpad + and Numpad - mappings.
- Modifier validation and duplicate detection across all direct and relative actions.
- Relative navigation uses the official PhoneBox 0.9.31 `/api/goto/next` and `/api/goto/prev` webhooks without a local cursor.
- Native PhoneBox relative-navigation endpoint paths and SHA-256 checksum parsing for the update package.
- Embedded update-helper resource presence.
- Validation of a marked release-package folder and rejection of a repository folder containing `.git`.
- Loopback URL validation and settings JSON round-trip.
- Dispatch to the HWND-owning thread and rejection of off-thread hotkey manager mutation.

## Integration and update-security regression checklist (not fully automated)

Os itens desta seção descrevem testes de integração e regressão que precisam ser executados em ambiente controlado. A presença deles neste plano não significa que já foram executados. O CI atual compila e executa os self-tests; ele não simula toda a rede local, downloads reais ou o helper PowerShell de atualização.

- Confirm the release signer refuses a missing/malformed private key and a valid RSA private key that does not match the public key embedded in `UpdateManager.cs`; confirm a matching key produces an RSA-PSS signature that the embedded public key verifies.
- Confirm the published v1.5.4 transition release contains both ZIP names with byte-identical content, a two-entry `SHA256SUMS.txt`, and a valid RSA-PSS signature over the exact manifest bytes.
- Confirm a 1.5.3 installation selects the legacy ZIP checksum and can complete the 1.5.4 update automatically. Record that the old updater validates SHA-256 only and does not authenticate the manifest signature.
- Confirm a 1.5.4 installation selects only the signed ZIP checksum and rejects a missing, invalid, or altered signature.
- Confirm releases from v1.5.5 onward contain only `PhoneBoxKeyboardAddon-signed-win-x64.zip`, `SHA256SUMS.txt`, and `SHA256SUMS.txt.sig`, with no legacy ZIP alias.
- Confirm an altered checksum, altered signature, missing signature, duplicate package checksum, non-semver tag, malformed ZIP, duplicate ZIP entry, nested ZIP path, extra unlisted file, missing manifest file, and incorrect internal SHA-256 are rejected before PowerShell is launched.
- Confirm downloads stop when package/checksum/signature exceed their respective limits, including when the server omits `Content-Length`.
- Confirm asset redirects to non-HTTPS or untrusted hosts are rejected while official GitHub release asset hosts continue to work.
- Confirm the helper validates the exact installation directory, rejects reparse points, checks both staged executable ProductVersion values, and repeats ZIP manifest/hash validation.
- Confirm the updater only attempts backup cleanup after the new process returns HTTP 200 from `/health` with the expected version. Also inject a failure while deleting each backup separately and verify cleanup cannot trigger an unsafe partial rollback.
- Simulate startup failure and verify the new process is terminated, both previous executables are restored, and the old application restarts.
- Confirm API requests without or with an incorrect session token receive HTTP 403, while requests from the current settings page continue working.
- Confirm more than 16 simultaneous local connections are rejected with HTTP 503 and slow header/body uploads exceed the configured request-read timeout.
- Confirm POST requests with non-JSON Content-Type, duplicate headers, Transfer-Encoding, or cross-site Fetch Metadata are rejected.
- Confirm `/health` exposes only process-running and version state and is sufficient for the updater startup handshake.

## Manual Windows acceptance checklist

1. Install with `powershell -ExecutionPolicy Bypass -File .\\scripts\\install.ps1`.
2. Run `Abrir-Configuracoes.exe` from the extracted package folder; after installation, also confirm the copied launcher exists beside the main executable in `%LOCALAPPDATA%\Programs\PhoneBoxKeyboardAddon` and has the PhoneBox icon.
3. Confirm the PhoneBox connection test succeeds while PhoneBox 0.9.31 or later is running.
4. With at least ten enabled pages, configure and test all direct slots 1–10. Confirm Numpad 0 can be used for page 10.
5. Test Next/Previous on a panel with more than ten enabled pages.
6. Confirm Next stops at the last page and Previous stops at the first page (no wraparound).
7. Navigate to a different page by touch/swipe, then use Next/Previous and confirm PhoneBox advances from the page actually displayed.
8. Trigger a direct-page shortcut and then Next/Previous; confirm PhoneBox follows its current page state.
9. Simulate a PhoneBox connection failure while pressing Next/Previous; verify the add-on reports the request failure.
10. Change each shortcut with **Capturar**, including a combination already registered by the add-on. Confirm the add-on suspends its hotkeys while listening, accepts the new combination, and restores hotkeys after capture and save. Repeat Save and Capture several times.
11. Cancel capture and confirm all previous hotkeys are restored. Close the settings tab while capture is active and confirm the 60-second lease restores hotkeys automatically.
12. Disable one direct slot, Next, and Previous individually; confirm each stops firing. Re-enable them and confirm they work.
13. Disable all shortcuts and confirm every action is inactive; re-enable them.
14. Configure a duplicate combination between a direct page and Next/Previous; confirm the settings API rejects it with a clear validation message.
15. Reserve a conflicting hotkey in another application and confirm the UI reports that Windows could not register it.
16. Enable startup, sign out/in or restart Windows, and confirm the add-on starts without a console, main window, or tray icon.
17. Open Settings using `Abrir-Configuracoes.exe` while the background instance is running and confirm a second process is not created.
18. Publish a controlled test release, open the settings panel, confirm the update notice and version comparison, then run the update. Confirm the RSA-PSS signature over SHA256SUMS.txt is validated before the package hash, ZIP inventory and internal manifest; verify the installed main executable and launcher are replaced, settings/logs/shortcuts remain intact, the new process passes /health with the expected version, and the add-on restarts.
19. Simulate a bad package/checksum and confirm installation is refused without changing the installed executable. Simulate a helper replacement/startup failure and confirm the previous executable is restored.
20. Run `scripts\\uninstall.ps1`; confirm the app and shortcuts are removed while settings/logs remain unless `-RemoveSettings` is specified.
21. Install from the official ZIP in a dedicated extraction folder. Confirm the installer creates `%APPDATA%\PhoneBoxKeyboardAddon\package-source.txt` and the hidden `.phonebox-keyboard-addon-package` marker, and that the panel enables **Also delete the extracted package folder**. Uninstall without selecting it and confirm the folder remains.
22. Reinstall from the same official ZIP, select package-folder removal, confirm the warning, and verify the extracted folder is deleted only after the app exits. Repeat after adding an unlisted file and after modifying a listed file; the option must be disabled in both cases. Confirm that a validation failure is reported in the install/uninstall output or uninstall log, not silently swallowed.
23. Repeat using a source checkout containing `.git`; confirm the package-folder option is unavailable.
24. Upgrade a 1.5.2 installation using the in-panel updater; confirm the folder option remains unavailable until `install.ps1` is run once from the official 1.5.3 ZIP. When upgrading in-place, confirm the original unmodified 1.5.2 BAT launcher is removed and replaced by the EXE launcher; a modified BAT must be preserved and block package-folder removal.
25. Run `Abrir-Configuracoes.exe` before installation and confirm it displays a helpful message; install, run both launcher copies, and confirm they open the existing settings panel without creating a second add-on process. Delete the extracted package folder manually and confirm the installed copy still opens Settings.
26. Repeat the in-panel uninstall with both data/package options as needed; verify `%LOCALAPPDATA%\Programs\PhoneBoxKeyboardAddon` itself is removed (not merely emptied), and inspect `%TEMP%\PhoneBoxKeyboardAddon-uninstall.log` for the helper's attempt count and the final success/failure summary. Confirm a failure is never logged as a successful uninstall.

## Next/Previous navigation

PhoneBox 0.9.31 or later is required. The add-on delegates relative navigation to the official `POST /api/goto/next` and `/api/goto/prev` webhooks; PhoneBox handles the current-page state and stops at the first/last page.

## Environment limitations

Global hotkey capture, Windows startup integration, USB-connected PhoneBox navigation, and self-contained Windows publishing must be validated on a Windows machine. GitHub Actions runs the Windows build and built-in checks; hardware and user-session acceptance still requires local testing.


## Testes adicionais da versão 1.2.0

1. Com `ShowTrayIcon=false`, iniciar o complemento em segundo plano e confirmar que nenhum ícone do complemento aparece na área de notificação.
2. Abrir **Configurações** pelo arquivo `Abrir-Configuracoes.exe`, habilitar **Mostrar ícone na bandeja** e salvar. Confirmar que o ícone aparece sem reiniciar o processo.
3. Abrir o menu do ícone: confirmar **Abrir configurações**, alternância de atalhos globais e **Sair**.
4. Desabilitar os atalhos pelo menu da bandeja; confirmar no painel e por hotkey que foram desregistrados. Habilitá-los novamente.
5. Desabilitar o ícone pelo painel e salvar; confirmar que desaparece imediatamente, mas o processo e as hotkeys continuam funcionando.
6. Reiniciar o complemento com a opção ligada e confirmar que o ícone volta; repetir com a opção desligada e confirmar ausência.
7. Modificar `Web/settings.css`, publicar novamente e confirmar que a alteração visual aparece em `/settings.css`.


### Status summary and uninstall

- Confirm the `/api/status` response includes `registeredCount`, `enabledRegistrationCount` and `actionCount`, and that the panel displays those server-provided totals rather than inferring the totals from JSON property enumeration.

- Confirm the status card reports 12 configurable actions and a non-zero enabled count when default hotkeys are enabled.
- Disable all shortcuts and confirm the registered count becomes zero while enabled/configurable totals remain accurate.
- Enable the tray icon and confirm the custom PhoneBox Keyboard icon appears; disable it and confirm the icon disappears.
- Open the settings panel from the installed executable and run the in-panel uninstall with the data-preservation checkbox unchecked; confirm the program and shortcuts are removed while settings/logs remain.
- Reinstall, then repeat with the data-removal checkbox checked and confirm settings/logs are removed only after explicit confirmation.
- Run the panel from a development/publish folder and confirm in-panel uninstall is unavailable.


## Versão 1.3.0 — status, ícone e desinstalação

1. Confirmar que `/api/status` fornece `registeredCount`, `enabledRegistrationCount` e `actionCount`. Com os padrões, a interface deve mostrar 9 ações habilitadas de 12 ações configuráveis; o total efetivamente registrado depende de conflitos de hotkey no Windows.
2. Desabilitar globalmente os atalhos e confirmar que o contador de registrados passa a zero, enquanto os totais de ações habilitadas/configuráveis continuam corretos.
3. Habilitar o ícone da bandeja e verificar o ícone personalizado em 16/32 px, menu de contexto e duplo clique; desabilitar e confirmar que ele desaparece.
4. Abrir o painel pela instalação padrão usando `Abrir-Configuracoes.exe`. Confirmar que a opção de desinstalar fica habilitada.
5. Desinstalar sem marcar a remoção de dados: confirmar que o executável, atalhos antigos do Menu Iniciar e Startup são removidos, enquanto `settings.json` e logs permanecem.
6. Reinstalar, marcar a remoção de dados, confirmar duas vezes e verificar que configurações/logs também são removidos.
7. Executar uma cópia de desenvolvimento/publicação fora da pasta instalada e confirmar que o painel não oferece desinstalação dessa cópia.
8. Instalar por um ZIP oficial 1.5.3 extraído em pasta própria; confirmar que a opção de remoção da pasta extraída fica habilitada e que o painel só apaga essa pasta após confirmação explícita.

## Bilingual UI regression

- Switch from PT to EN and confirm all panel labels, generated shortcut rows, status text, capture dialog, confirmations, and toast messages are English.
- Switch back to PT and confirm Brazilian Portuguese is restored.
- Restart the add-on and confirm the last selected language is retained.
- Upgrade from an earlier settings file without `uiLanguage`; confirm it defaults to `pt-BR` without resetting shortcuts.


## Auditoria documental e evidências — versão 1.5.4 (30/11/2026)

### Verificações manuais informadas como concluídas

Durante a validação do candidato 1.5.4, foram informados como concluídos: abertura do painel de configurações; conexão com o PhoneBox; atalhos diretos das posições 1 a 7; ações Next/Previous; captura, alteração, salvamento e restauração dos atalhos; e cancelamento da captura.

Esses resultados não comprovam, por si só, os itens abaixo. Em particular, **não há evidência registrada de que os slots 8 a 10, incluindo Numpad 0 para a posição 10, tenham sido testados manualmente**.

### Itens manuais ainda sem evidência registrada

- Testar os slots diretos 8, 9 e 10, incluindo Numpad 0.
- Testar Next/Previous com mais de dez páginas e nos limites da primeira e última página.
- Alterar a página por toque/swipe no PhoneBox e confirmar que Next/Previous parte da página realmente exibida.
- Testar colisões de hotkey com outro aplicativo, desativação individual e desativação global.
- Confirmar inicialização automática após reiniciar ou entrar novamente no Windows.
- Executar as combinações de desinstalação e validar a preservação/remoção dos dados e da pasta extraída.
- Executar a migração real de uma instalação 1.5.3 para 1.5.4 pelo atualizador legado. A publicação dos dois nomes de ZIP e a igualdade dos arquivos foram verificadas no release, mas isso não equivale a validar a atualização ponta a ponta em uma instalação 1.5.3.
- Executar uma atualização assinada de 1.5.4 para uma versão posterior, quando ela existir, incluindo falhas induzidas de assinatura, download, substituição, inicialização e rollback.

### Lacunas da automação na versão 1.5.4

Os self-tests atuais cobrem verificações unitárias e de lógica interna, mas não exercitam um servidor TCP real nem a cadeia completa de atualização. Permanecem sem integração automatizada dedicada:

- Solicitações HTTP reais para token ausente/incorreto/correto, Host/Origin/Fetch Metadata, Content-Type, cabeçalhos duplicados, Transfer-Encoding, limites de tamanho, clientes concorrentes e timeout de leitura.
- Redirecionamentos reais, downloads interrompidos ou acima do limite, respostas sem Content-Length e validação completa de arquivos ZIP hostis.
- Execução do helper PowerShell em diretório de instalação descartável, inclusive falhas separadas durante substituição, inicialização, restauração e exclusão de backups.

Esses cenários devem ganhar testes de integração repetíveis antes de serem tratados como cobertos pelo CI. Até lá, devem ser executados manualmente conforme os itens deste plano e registrados com versão, ambiente e resultado.

### Problemas conhecidos identificados na auditoria 1.5.4

1. **Rollback após limpeza de backups:** depois de o novo processo passar pelo endpoint /health, o helper remove primeiro o backup do aplicativo e depois o backup do launcher, ainda dentro do bloco que pode disparar rollback. Se a primeira exclusão funcionar e a segunda falhar, o fluxo entra no tratamento de falha sem possuir os dois backups originais. Corrigir antes da próxima release: depois da confirmação de saúde, considerar a atualização confirmada e fazer a limpeza dos backups como melhor esforço, sem iniciar rollback por falha de limpeza; registrar aviso e manter qualquer backup remanescente para remoção posterior.
2. **Recuperação de configuração:** o carregamento de configuração deve distinguir JSON malformado de falhas transitórias de leitura, acesso ou armazenamento. Apenas corrupção real do conteúdo deve acionar a recuperação por backup/padrões; erros de I/O/permissão devem ser reportados sem arriscar substituir uma configuração válida.
3. **Proteção da branch principal:** o workflow CI executa o job windows-build em pull requests, mas o ruleset só bloqueia merge por CI quando esse nome de status estiver explicitamente configurado como obrigatório. Confirmar a regra no GitHub; a existência do workflow não basta.

