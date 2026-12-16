# Rings

[English](README.md)

Seu uso do Claude na barra de menus do macOS.

- **Anel de fora:** semana. **Anel de dentro:** janela de 5 h. **Centro:** hora em que a janela vira.
- Laranja a partir de 75%, vermelho a partir de 90%.
- Cores, espessura, posição dos anéis e horário mudam em **Ajustes** (engrenagem do painel).
- **Estatísticas** (gráfico de barras no painel): tokens do Claude Code por dia, semana, mês ou ano, separados por modelo, tipo e projeto.
- Clique no ícone para ver percentuais, contagem regressiva e opções.

## Instalar

Precisa do macOS 14 ou mais novo e do `claude` instalado e com login feito.

1. Baixe o `.zip` em [Releases](https://github.com/pksasso/Rings/releases), abra e arraste **Rings** para Aplicativos.
2. Abra o app. O macOS vai bloquear, porque ele não é autenticado pela Apple.
3. Vá em **Ajustes do Sistema › Privacidade e Segurança** e clique em **Abrir Mesmo Assim**. É só na primeira vez.

Para compilar você mesmo (precisa do Xcode):

    ./build.sh install

## Como funciona

Roda `claude -p /usage` a cada 5 min (ajustável; no mínimo 15 no modo de pouca energia), logo após cada virada e ao abrir o painel.
Não gasta tokens, não lê credenciais e para com a tela apagada.
O campo `usage_report` dessa saída não é documentado: se uma versão futura do `claude` mudar o formato, ajuste `UsageParser`.

As estatísticas vêm dos registros do Claude Code neste Mac (`~/.claude/projects`), lidos só com a janela aberta. Os totais por hora ficam em `~/Library/Application Support/Rings/tokens.json` e continuam lá quando o Claude Code apaga sessões antigas. O claude.ai e outros aparelhos não entram.

## Testes

    swift test

## Licença

[MIT](LICENSE)
