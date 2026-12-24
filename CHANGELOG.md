# Changelog

Todas as mudanças relevantes deste projeto são registradas neste arquivo.
O formato segue a ideia do [Keep a Changelog](https://keepachangelog.com/pt-BR/)
e o projeto usa versionamento semântico.

## [Unreleased]

### Added

- **Melhoria 1 — Assistente visual de configuração no popup**
  - Novo botão **Assistente de configuração** no popup sem apps configurados,
    mantendo os botões existentes de criar configuração padrão e detectar apps
    (`--init`).
  - Fluxo em duas etapas: escolha de apps instalados com busca por nome,
    `desktopId` e classe; depois ordenação e ajuste de workspace de cada app.
  - Descoberta via `bin/generate-hypr-rules --discover` usando `Process` +
    `StdioCollector`, com tratamento de erro e opção de tentar novamente.
  - Gravação da configuração montada no QML via nova flag
    `bin/generate-hypr-rules --init PATH --from-json --force`, preservando
    backup automático, escrita atômica e validação do schema.
  - Feedback visual de sucesso (aviso temporário no popup e recarga imediata da
    configuração) e de erro (detalhes no próprio assistente).
  - Novas chaves de i18n em `en.json` e `pt-BR.json`.
  - Testes automatizados para `--from-json` (sucesso, backup, recusa de
    sobrescrita, JSON inválido, workspace inválido e combinações de flags
    inválidas) e checagens estáticas dos ganchos do assistente no QML.
- **Melhoria 2 — Comando de diagnóstico `--doctor` / `--validate`**
  - Novas flags `--doctor` e `--validate` (aliases) em `bin/generate-hypr-rules`,
    com saída humana legível e `--json` para automação.
  - Validação somente leitura do config: existência/leitura, JSON, schema
    (`notify`, `icon`, `launchGraceSeconds`, `keybind`, `defaultProfile`,
    `apps` e `profiles`), workspaces inválidos/duplicados e classes ou títulos
    duplicados em cada lista de apps.
  - Verificação dos executáveis de cada app, permissões de execução de
    `bin/*`, ferramentas externas (`hyprctl`, `uwsm-app`, `notify-send`, `luac`)
    e integração das regras geradas (`workspace-launcher.lua` existente e
    `require("hypr.workspace-launcher")` em `hyprland.lua`).
  - Código de saída `0` quando não há erros e `1` quando há problemas; avisos
    (regras não geradas, require ausente, ferramentas opcionais ausentes) não
    interrompem o comando. `--doctor` nunca grava arquivos, cria backups ou
    recarrega o Hyprland.
  - Testes automatizados cobrindo config válido, modo `--json`, aliases,
    ausência de escrita/reload, avisos, JSON quebrado, schema inválido,
    executável ausente, workspaces/classes duplicados e conflitos de flags.
  - Validação final (23/12/2026): 21 blocos de teste em
    `tests/test-scripts.sh`, `omarchy plugin validate .`, `qmllint` e
    `--doctor` no config real do plugin instalado passaram sem erros
    (11 OK, 0 avisos, 0 erros).
- Documentação do assistente visual, da flag `--from-json` e do diagnóstico
  `--doctor`/`--validate` no `README.md`.
- **Melhoria 3 — Correspondência flexível de janelas por aplicativo**
  - Novos campos opcionais no schema dos apps (raiz e perfis):
    `classAliases` (até 32 classes alternativas), `initialClass` e
    `titleAliases` (até 32 títulos alternativos), preservando compatibilidade
    com configurações existentes.
  - `bin/launch-setup`: detecção de janela aberta passa a aceitar qualquer
    classe de `class`/`classAliases`/`initialClass` contra `class` e
    `initialClass` do `hyprctl clients`, além de `matchTitle`/`titleAliases`
    contra o título; apps com apenas alias ou `initialClass` também funcionam
    como seletores (incluindo `--status`, `--dry-run`, `--app` e o worker de
    `enforceWorkspace`, que agora recebe os aliases).
  - `bin/generate-hypr-rules`: combina múltiplas classes/títulos em regex
    ancorada segura (ex.: `"^(foo|bar)$"`) em um único `o.window(...)`,
    mantendo o formato anterior quando não há aliases e preservando a
    deduplicação entre perfis; `--init --from-json` preserva os novos campos.
  - `--doctor` / `--validate`: valida tipos, limites e conteúdo de
    `classAliases`, `initialClass` e `titleAliases`, detecta classes/títulos
    duplicados entre todos os seletores (incluindo aliases) e aceita os novos
    campos como seletores válidos.
  - Novo `--discover --running`: cruza o scan de `.desktop` com
    `hyprctl clients -j` e acrescenta `running`, `observedClasses`,
    `observedTitles` e `windows` a cada app descoberto para sugerir os valores
    reais de classe/título; exige `--discover` e falha claramente se
    `hyprctl` estiver indisponível.
  - Testes automatizados cobrindo detecção por qualquer alias, `initialClass`
    quando a classe muda após o mapeamento, `titleAliases`, regras Lua válidas
    com `luac -p`, deduplicação entre perfis, preservação via `--from-json`,
    validação/duplicidade no `--doctor`, `--discover --running`, worker de
    `enforceWorkspace` com alias/`initialClass` e erros de uso de `--running`.
  - Documentação dos novos campos, exemplo de seletor flexível e de
    `--discover --running` no `README.md`.
  - Validação final (23/12/2026): 22 blocos de teste em `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` e `--doctor` no config real do plugin
    instalado passaram sem erros.

### Fixed

- Correções de documentação: seções remanescentes em português no `README.md`
  traduzidas para inglês, adicionada seção de requisitos, link para `LICENSE`,
  descrição atualizada de seletores flexíveis e comando de `qmllint` com
  fallback para `/usr/share/omarchy`; pequenos ajustes de redação no
  `CHANGELOG.md` e registro da validação final da Melhoria 3.

## Progresso das melhorias (`MELHORIAS.txt`)

- [x] 1. Assistente visual de configuração no popup
- [x] 2. Comando de diagnóstico `--doctor` / `--validate`
- [x] 3. Correspondência flexível de janelas por aplicativo
- [ ] 4. Templates, presets e pré-visualização
- [ ] 5. CI no GitHub Actions
- [ ] 6. Versionamento, changelog e releases
- [ ] 7. Mais idiomas
- [ ] 8. Mais ações no popup
- [ ] 9. Versionamento/migração do schema da configuração
- [ ] 10. Documentação de soluções de problemas

## [1.0.0] - 2026-12-23

### Added

- Versão base do plugin `ltm.workspace-launcher` com lançamento idempotente de
  apps em workspaces silenciosos a partir da barra do Omarchy.
- Configuração JSON validada, perfis múltiplos, `matchTitle`,
  `enforceWorkspace`, `keybind` integrado e geração/sincronização automática de
  regras Lua do Hyprland.
- Autodescoberta de apps via `.desktop` (`--discover`), criação inicial de
  configuração (`--init`), status no popup e suporte a `en`/`pt-BR`.
