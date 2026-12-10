# Publicação e manutenção do repositório

## Publicação da 1.5.5

A branch `publish/v1.5.5`, criada no commit integrado à `main`, aciona a publicação desta versão. O workflow repete os testes, assina o manifesto e cria a tag no commit testado. O fluxo por tag continua disponível.

1. Abra o PR e aguarde o job Windows. Confira no log o teste do ZIP final em Windows PowerShell, a migração manual da 1.5.4, o rollback com launcher bloqueado e a resposta HTTP real do painel.
2. Teste a candidata com o PhoneBox em um perfil descartável. Registre versão do Windows, versões de origem/destino, preferências antes/depois e resultado de cada caso de docs/TEST-PLAN.md.
3. Nas notas da release, explique como tentar a atualização pelo painel, conferir a versão após a reinicialização e recuperar pelo ZIP se a 1.5.4 fizer rollback. Registre o resultado da migração com o manifesto final assinado antes de classificá-la como validada.
4. Antes da tag, revise a proteção das tags v* e habilite releases imutáveis se disponíveis para o repositório. Restrinja criação de tags aos publicadores e bloqueie alteração/exclusão. A regra da main e o teste de ancestralidade no workflow complementam esses controles.
5. Após aprovação da candidata, registre a data real no CHANGELOG e remova o aviso de candidata dos READMEs mantendo as instruções de migração. O workflow assina o manifesto apenas na publicação. Confira o ZIP assinado, SHA256SUMS.txt e SHA256SUMS.txt.sig.

### Continuidade da chave de atualização

Mantenha uma cópia de recuperação protegida da chave de assinatura. Para rotação planejada, distribua primeiro uma versão de transição assinada pela chave atual que reconheça a próxima chave. Valide a ponte com instalações antigas antes de começar a assinar exclusivamente com a nova chave. Em caso de comprometimento, suspenda a distribuição automática e documente uma reinstalação por canal independente de confiança.

Este documento é destinado a mantenedores e colaboradores. Usuários finais devem seguir as instruções de instalação e uso do `README.md`.

## Repositório oficial

- URL: https://github.com/Ultraalmir/Keyboard-Addon-for-PhoneBox
- Branch principal: `main`
- Última versão publicada: `1.5.5` (02/12/2026)
- Próxima versão: nenhuma versão posterior anunciada.

## Requisitos para compilar

- MinGW-w64 x64 com `gcc` e `windres` no PATH para compilar o launcher nativo. A versão do recurso é obtida do projeto principal.

- Windows 11 x64 em uma versão compatível com .NET 10; ou Windows 10 somente em edições Enterprise/LTSC ainda dentro do ciclo de suporte da Microsoft e compatíveis com .NET 10. Consulte a [matriz de compatibilidade do .NET](https://learn.microsoft.com/dotnet/core/install/windows) e o [ciclo de vida do Windows](https://learn.microsoft.com/windows/release-health/release-information).
- .NET 10 SDK (10.0.x).
- Git for Windows para operações de versionamento e publicação.

Consulte a [matriz oficial de sistemas operacionais suportados pelo .NET](https://learn.microsoft.com/dotnet/core/install/windows). O executável distribuído é autocontido; o SDK é necessário apenas para compilar a partir do código-fonte.

## Compilar, executar os testes e empacotar

Abra o PowerShell na raiz do repositório e execute, nesta ordem:

```powershell
.\scripts\validate-version.ps1
.\scripts\validate-powershell.ps1
.\scripts\publish-windows.ps1
.\scripts\package.ps1
```

`validate-version.ps1` confirma que `Version` e `InformationalVersion` do aplicativo e do launcher, `ProductInfo.Version`, os badges dos dois READMEs e a primeira seção versionada do changelog estão sincronizados. `validate-powershell.ps1` analisa a sintaxe de todos os `.ps1` em `scripts/` e nos helpers incorporados em `src/PhoneBoxKeyboardAddon/`, incluindo o helper de limpeza da instalação. O `package.ps1` verifica as versões embutidas e as datas dos arquivos-fonte para não reutilizar artefatos desatualizados e valida o inventário e os hashes do ZIP concluído antes de escrever o checksum externo.

O script `publish-windows.ps1` restaura as dependências, compila o projeto principal em Release, executa os testes internos (`--self-test`) e publica dois executáveis Windows `win-x64` autocontidos: o aplicativo em `artifacts\publish\PhoneBoxKeyboardAddon.exe` e o launcher em `artifacts\publish-launcher\Abrir-Configuracoes.exe`. O launcher incorpora o mesmo ícone ICO do aplicativo.

O script `package.ps1` reúne os arquivos publicados, o README, o launcher, a licença e os scripts de instalação/desinstalação em `artifacts\PhoneBoxKeyboardAddon-signed-win-x64.zip`. Também gera `PhoneBoxPackage.manifest` dentro do ZIP, com o inventário e os hashes SHA-256 dos arquivos que serão usados para validar a remoção opcional da pasta extraída. Gera ainda `artifacts\SHA256SUMS.txt`, com o nome e o SHA-256 do ZIP, no mesmo formato que o atualizador espera. A opção `-IncludeLegacyTransitionPackage` gera, adicionalmente, uma cópia byte a byte com o nome antigo `PhoneBoxKeyboardAddon-win-x64.zip` e acrescenta seu hash ao manifesto. Esse modo é reservado à migração da versão 1.5.4.

### Validação manual

Depois da publicação, os comandos abaixo podem ser executados separadamente:

```powershell
& .\artifacts\publish\PhoneBoxKeyboardAddon.exe --self-test
& .\artifacts\publish\PhoneBoxKeyboardAddon.exe --settings
```

- `--self-test` executa as verificações internas e retorna um código de saída apropriado para automação.
- `--settings` inicia ou reutiliza o processo do complemento e abre o painel local de configurações no navegador.
- `Abrir-Configuracoes.exe` abre o mesmo painel na instalação padrão e exibe uma mensagem informativa quando o aplicativo ainda não está instalado. O instalador copia o launcher para a pasta do aplicativo, junto do executável principal.

Se a política de execução do PowerShell bloquear os scripts, use um bypass apenas para a sessão atual (não altere a política permanente da máquina):

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
```

## Primeiro envio de um clone/fonte novo

Execute na raiz do projeto. Se o repositório Git já estiver inicializado e o remoto já estiver configurado, não repita `git init` nem `git remote add`.

```powershell
git init
git add .
git commit -m "Initial import: PhoneBox Keyboard Add-on"
git branch -M main
git remote add origin https://github.com/Ultraalmir/Keyboard-Addon-for-PhoneBox.git
git push -u origin main
```

## Atualizações posteriores

As alterações devem entrar por pull request; não faça commits de trabalho diretamente em `main`. Crie uma branch a partir da versão atualizada de `main`, implemente a alteração, revise o diff e envie a branch:

```powershell
git switch main
git pull --ff-only
git switch -c tipo/descricao-curta
git status
git diff --check
git add .
git commit -m "Describe the change"
git push -u origin tipo/descricao-curta
```

Abra um pull request para `main`, confira se o job `windows-build` do workflow **CI** terminou com sucesso e resolva todas as falhas antes do merge. Depois do merge, confirme que `main` contém o commit esperado. A regra de proteção também deve exigir o status check `windows-build` e, de preferência, exigir que a branch esteja atualizada antes do merge. **Atenção:** a configuração do ruleset é independente do YAML; enquanto o status check não estiver marcado como obrigatório no ruleset, o GitHub apenas exibirá o resultado do CI e não bloqueará automaticamente um merge por falha.

Não inclua executáveis locais, arquivos `bin/`, `obj/`, `artifacts/`, logs ou configurações pessoais. O `.gitignore` exclui os diretórios de build e arquivos locais conhecidos; confira sempre `git status` antes de confirmar.

## CI e publicação de Release

O workflow **CI** é acionado em pushes para `main`/`master`, pull requests e execução manual. O job exigível para proteção da branch é `windows-build`. Ele valida a consistência das versões, analisa a sintaxe de todos os scripts PowerShell do instalador e dos helpers, restaura, compila, executa os self-tests, empacota e publica um pacote de teste como artefato. O CI do GitHub não substitui testes manuais que dependem de hotkeys globais, sessão do Windows, conexão real com PhoneBox ou execução do helper de atualização.

Antes de publicar uma Release, confirme que o CI da versão desejada terminou com sucesso. Atualize a versão em todos os pontos de origem: `src/PhoneBoxKeyboardAddon/PhoneBoxKeyboardAddon.csproj` (`Version` e `InformationalVersion`), `src/PhoneBoxKeyboardAddon/AddonPaths.cs` (`ProductInfo.Version`) e badges dos dois READMEs. Atualize o cabeçalho da versão no `CHANGELOG.md` de `Em preparação` para a data real no formato `YYYY-MM-DD`; atualize também `docs/PUBLISHING.md` para refletir a nova última versão publicada e a próxima versão em preparação, quando existir. Abra um pull request para `main`, aguarde o `windows-build` verde e faça o merge. Confirme que `main` contém o commit que será publicado. O workflow de Release confere a tag, os metadados de versão e a data do changelog antes de compilar. Só então crie e envie a tag correspondente, substituindo `vX.Y.Z` pela versão escolhida:

```powershell
git tag vX.Y.Z
git push origin vX.Y.Z
```

O workflow **Release**, acionado por tags `v*`, primeiro exige que a tag corresponda à versão do aplicativo, do launcher e de `ProductInfo.Version`, e que o changelog contenha uma data válida para essa versão. Em seguida, analisa a sintaxe dos helpers, compila os dois executáveis Windows x64 autocontidos, valida o inventário e os hashes internos do ZIP, gera `SHA256SUMS.txt`, assina os bytes exatos do manifesto com RSA-PSS/SHA-256 e publica o ZIP, o checksum e `SHA256SUMS.txt.sig` na página **Releases** do GitHub. O job de assinatura também compara a chave pública derivada do secret com a chave pública incorporada ao atualizador; uma chave ausente ou divergente interrompe a publicação. O launcher `Abrir-Configuracoes.exe` é incluído no ZIP oficial com ícone incorporado. O comando de publicação usa `--verify-tag` para confirmar que a tag existe.

### Migração automática para a primeira release assinada

A release **1.5.4** é a ponte de compatibilidade para instalações 1.5.3 ou anteriores. Ela publica dois nomes para o mesmo ZIP, com conteúdo rigorosamente idêntico:

- `PhoneBoxKeyboardAddon-win-x64.zip`: nome que o atualizador antigo (1.5.3) procura e valida pelo SHA-256.
- `PhoneBoxKeyboardAddon-signed-win-x64.zip`: nome que o atualizador novo procura e valida por assinatura RSA-PSS.

O `SHA256SUMS.txt` da 1.5.4 contém as duas entradas, e o workflow assina o manifesto completo. Assim, o atualizador antigo encontra a entrada com o nome antigo e conclui a atualização automática; o atualizador novo verifica a assinatura de todo o manifesto e usa somente a entrada do pacote `-signed-`. Não é necessário baixar e instalar a 1.5.4 manualmente quando o atualizador 1.5.3 consegue acessar a release e a instalação atende aos requisitos de atualização automática.

A compatibilidade de transição é publicada somente quando a tag é exatamente `v1.5.4`. A partir da **1.5.5**, o pacote legado deixa de ser gerado e publicado: o atualizador exige o ZIP assinado, o manifesto e sua assinatura. Não existe fallback para SHA-256 sem assinatura nas versões novas.

A transição 1.5.4 ainda herda o limite de segurança do atualizador antigo: SHA-256 isolado verifica que o arquivo corresponde ao hash publicado, mas não autentica quem publicou o hash. A partir da 1.5.4 instalada, a assinatura RSA-PSS autentica o manifesto antes da atualização.

### Chave de assinatura do atualizador

O atualizador verifica a assinatura RSA-PSS de `SHA256SUMS.txt` usando a chave pública fixada em `UpdateManager.cs`. A chave privada correspondente nunca deve ser adicionada ao repositório. Configure em **Settings → Secrets and variables → Actions** o secret de repositório `PHONEBOX_UPDATE_SIGNING_PRIVATE_KEY`, contendo o PEM privado RSA correspondente à chave pública incorporada. Antes de assinar, `scripts/sign-release-manifest.ps1` deriva a chave pública do segredo, compara-a com a chave pública de `UpdateManager.cs`, assina o manifesto e verifica a assinatura gerada. Se o segredo estiver ausente, inválido ou pertencer a outra chave, a publicação é interrompida antes de criar a Release.

A chave privada de produção deve ser armazenada em local seguro, com acesso restrito e backup protegido. Não a coloque em arquivos versionados, artefatos públicos, logs ou variáveis não secretas. A rotação exige publicar a nova chave pública no aplicativo e manter a chave privada correspondente no secret antes de lançar a versão que exige a nova assinatura.

## GitHub Pages

A página estática fica em `site/` e é publicada pelo workflow `.github/workflows/pages.yml` quando há alterações em `site/**` ou no próprio workflow. Para testar manualmente, use **Actions → Deploy project website → Run workflow**. As configurações do repositório devem usar **Settings → Pages → Build and deployment → Source: GitHub Actions**.

## Checklist do mantenedor

1. Valide as versões e a sintaxe dos scripts com `scripts\validate-version.ps1` e `scripts\validate-powershell.ps1`.
2. Compile em Windows 11 x64 ou em uma edição/versão Windows 10 LTSC/Enterprise suportada, usando o .NET 10 SDK: `scripts\publish-windows.ps1`.
3. Confirme os self-tests e siga `docs/TEST-PLAN.md` para os testes que dependem do Windows e do PhoneBox; registre o que foi efetivamente executado, sem converter itens de plano em resultados presumidos.
4. Confira os arquivos modificados com `git status` e `git diff --check`.
5. Atualize `CHANGELOG.md`, os READMEs e os documentos em `docs/` quando o comportamento, a compatibilidade, a instalação, o modelo de segurança ou o estado da Release mudar.
6. Envie as alterações por pull request. Antes do merge, exija o job `windows-build` no ruleset `Protect main` e confirme que o CI está verde. A existência do workflow, por si só, não torna o status obrigatório.
7. Só depois do merge e da confirmação do commit em `main`, crie a tag de Release. O workflow também exige data real no cabeçalho do changelog.
8. Após a publicação, confira os arquivos, o checksum, a assinatura e as notas em GitHub Releases.
9. Se o site tiver sido modificado, confira também a execução do workflow GitHub Pages e a página pública.
10. Teste o launcher com e sem instalação, nas cópias da pasta extraída e da pasta instalada, além das combinações de desinstalação (preservar dados, remover dados e remover também a pasta extraída). Acrescente um arquivo pessoal e altere um arquivo do pacote para confirmar que o manifesto bloqueia a remoção da pasta.

Para instalações 1.5.2, a atualização incremental não conhece o caminho onde o ZIP foi extraído. Para habilitar a remoção opcional da pasta antiga, extraia o ZIP 1.5.3 sobre o mesmo diretório e execute `install.ps1` nesse local. Se o pacote 1.5.3 for extraído em outro diretório, o caminho antigo não poderá ser inferido e precisará ser removido manualmente.
