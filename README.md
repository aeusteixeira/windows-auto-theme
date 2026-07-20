# windows-auto-theme

Alterna o tema **claro/escuro do Windows** automaticamente no nascer e no pôr do sol.

O Windows 10/11 deixa você trocar de tema na mão, mas — ao contrário do Android, do iOS e do macOS — **não tem agendamento por horário**. Este script resolve isso com uma tarefa agendada e zero processo residente.

- Sem instalador, sem app na bandeja, sem processo residente — só PowerShell e o Agendador de Tarefas do Windows.
- O nascer/pôr do sol é calculado **offline**, pela equação do NOAA. Não precisa de internet nem de API de clima.
- Acompanha as estações sozinho: em São Paulo o pôr do sol vai de 17:28 (junho) a 18:58 (janeiro).

## Instalação

1. Baixe o `.zip` da [última release](https://github.com/aeusteixeira/windows-auto-theme/releases/latest) e extraia numa pasta que você não vá apagar (ex.: `C:\Ferramentas\windows-auto-theme`).
2. Abra o `config.json` e coloque a sua cidade — há uma [tabela de coordenadas](#configuração) abaixo.
3. Duplo clique em **`instalar.bat`**.

Pronto. Não fica nada aberto e não aparece nada na bandeja: quem cuida da troca é o Agendador de Tarefas do Windows.

Para remover, duplo clique em **`desinstalar.bat`** (o tema atual é mantido).

> A pasta precisa continuar onde está — a tarefa aponta para esse caminho. Se você mover, rode o `instalar.bat` de novo no novo local.

<details>
<summary>Prefere linha de comando?</summary>

```powershell
git clone https://github.com/aeusteixeira/windows-auto-theme.git
cd windows-auto-theme
# edite o config.json
powershell -ExecutionPolicy Bypass -File .\auto-theme.ps1 -Install
```
</details>

## Uso

| Arquivo | O que faz |
|---|---|
| `instalar.bat` | Instala a tarefa agendada (duplo clique) |
| `desinstalar.bat` | Remove a tarefa (o tema atual é mantido) |

Ou direto pelo script:

| Comando | O que faz |
|---|---|
| `.\auto-theme.ps1` | Aplica o tema correto para o horário atual |
| `.\auto-theme.ps1 -Status` | Mostra sol de hoje, tema atual e a próxima virada |
| `.\auto-theme.ps1 -Install` | Registra a tarefa agendada |
| `.\auto-theme.ps1 -Uninstall` | Remove a tarefa (o tema atual é mantido) |

Exemplo de `-Status`:

```
  local ............ Sao Paulo  (-23.5505, -46.6333)
  agora ............ 20/07/2026 02:58
  nascer do sol .... 06:46
  por do sol ....... 17:38
  tema esperado .... escuro
  tema atual ....... escuro
  proxima virada ... 20/07 06:46
  tarefa ........... instalada (Ready), ultima execucao 20/07 02:50
```

## Configuração

```json
{
  "city": "Sao Paulo",
  "lat": -23.5505,
  "lon": -46.6333,

  "enabled": true,
  "includeTaskbar": true,

  "sunriseOffsetMin": 0,
  "sunsetOffsetMin": 0
}
```

| Campo | Descrição |
|---|---|
| `lat` / `lon` | Sua latitude e longitude. Longitude **negativa a oeste** (Brasil todo é negativo). |
| `enabled` | `false` pausa a troca sem precisar desinstalar a tarefa. |
| `includeTaskbar` | `true` troca também a barra de tarefas e o menu Iniciar (`SystemUsesLightTheme`). `false` muda só os apps. |
| `sunriseOffsetMin` | Minutos de deslocamento na virada para claro. Ex.: `30` clareia meia hora **depois** do nascer; `-30`, meia hora antes. |
| `sunsetOffsetMin` | Idem para a virada para escuro. Ex.: `-45` escurece 45 min antes do pôr do sol. |

Coordenadas de algumas capitais:

| Cidade | lat | lon |
|---|---|---|
| São Paulo | -23.5505 | -46.6333 |
| Rio de Janeiro | -22.9068 | -43.1729 |
| Belo Horizonte | -19.9167 | -43.9345 |
| Brasília | -15.7939 | -47.8828 |
| Porto Alegre | -30.0346 | -51.2177 |
| Recife | -8.0476 | -34.8770 |
| Manaus | -3.1190 | -60.0217 |
| Lisboa | 38.7223 | -9.1393 |

## Como funciona

A tarefa roda o script a cada 10 minutos. Ele calcula o nascer e o pôr do sol do dia, decide o tema esperado e — **só se estiver diferente** — escreve em:

```
HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize
    AppsUseLightTheme      0 = escuro, 1 = claro
    SystemUsesLightTheme   idem, para barra de tarefas e menu Iniciar
```

Depois dispara um `WM_SETTINGCHANGE` (`ImmersiveColorSet`) para que os apps já abertos peguem a mudança sem precisar reiniciar.

Como a escrita é condicional, o custo em regime normal é apenas ler duas chaves do registro — e o registro só é tocado 2x por dia.

### Por que repetição a cada 10 min, e não um gatilho na hora exata?

Reagendar a próxima virada a cada execução seria mais elegante, mas quebra quando a máquina está suspensa ou hibernando no exato momento do gatilho. A repetição é idempotente e se autocorrige: ao voltar do sleep, a próxima execução conserta o tema. O preço é uma defasagem de no máximo 10 minutos na virada — imperceptível, já que o crepúsculo dura mais que isso.

Para mudar o intervalo: `.\auto-theme.ps1 -Install -IntervalMinutes 5`.

## Notas

- **Não precisa de administrador.** Tudo acontece em `HKCU` (o seu usuário) e a tarefa é registrada só para você.
- A tarefa chama `run-hidden.vbs`, não o `powershell.exe` direto — assim **não pisca janela de console** a cada execução. Sem admin a tarefa só pode rodar como `Interactive`, e nesse modo o console apareceria por um instante; o `.vbs` lança o PowerShell com janela oculta e resolve isso. (`LogonType S4U`, que dispensaria o `.vbs`, exige o direito "logon como tarefa em lote" — só administrador concede.)
- O script é ASCII puro de propósito: o PowerShell 5.1 lê arquivos sem BOM como ANSI e embaralharia caracteres acentuados.
- Fora da faixa polar isso não importa, mas acima do Círculo Polar o script trata sol da meia-noite (sempre claro) e noite polar (sempre escuro).
- O log fica em `auto-theme.log`, ao lado do script, e só registra trocas de fato (limitado às últimas 500 linhas).

## Licença

MIT
