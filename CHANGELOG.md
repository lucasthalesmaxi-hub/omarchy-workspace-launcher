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
- Documentação do assistente visual e da flag `--from-json` no `README.md`.

## Progresso das melhorias (`MELHORIAS.txt`)

- [x] 1. Assistente visual de configuração no popup
- [ ] 2. Comando de diagnóstico `--doctor` / `--validate`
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
