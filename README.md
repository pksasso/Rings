# Rings

Seu uso do Claude na barra de menus do macOS.

- **Anel de fora:** semana. **Anel de dentro:** janela de 5 h. **Centro:** hora em que a janela vira.
- Laranja a partir de 75%, vermelho a partir de 90%.
- Cores, espessura, posição dos anéis e horário mudam em **Ajustes** (engrenagem do painel).
- Clique no ícone para ver percentuais, contagem regressiva e opções.

## Instalar

    ./build.sh install

Precisa do Xcode e do `claude` instalado e com login feito.

## Como funciona

Roda `claude -p /usage` a cada 5 min (ajustável; no mínimo 15 no modo de pouca energia), logo após cada virada e ao abrir o painel.
Não gasta tokens, não lê credenciais e para com a tela apagada.
O campo `usage_report` dessa saída não é documentado: se uma versão futura do `claude` mudar o formato, ajuste `UsageParser`.

## Testes

    swift test

## Licença

[MIT](LICENSE)
