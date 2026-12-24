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
  - Novas flags aliases `--doctor` e `--validate` em `bin/generate-hypr-rules`,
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
    executable ausente, workspaces/classes duplicados e conflitos de flags.
  - Validação final (23/12/2026): 21 blocos de teste em
    `tests/test-scripts.sh`, `omarchy plugin validate .`, `qmllint` e
    `--doctor` no config real do plugin instalado passaram sem erros
    (11 OK, 0 avisos, 0 erros).
- Documentação do assistente visual, da flag `--from-json` e do diagnóstico
  `--doctor`/`--validate` no `README.md`.

## Progresso das melhorias (`MELHORIAS.txt`)

- [x] 1. Assistente visual de configuração no popup
- [x] 2. Comando de diagnóstico `--doctor` / `--validate`
- [ ] 3. Correspondência flexível de janelas por aplicativo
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
