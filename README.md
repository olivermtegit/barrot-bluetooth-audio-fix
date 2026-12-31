# BARROT Bluetooth Audio Fix

A PowerShell utility for investigating and adjusting Bluetooth audio quality limits on BARROT USB Bluetooth adapters in Windows. Configure SBC bitpool and AAC/aptX Classic MTU limits without replacing the Bluetooth driver or flashing firmware.

[English](#english) | [Português (Brasil)](#português-brasil)

---

## English

### Why this exists

Some BARROT-based USB Bluetooth adapters can exhibit low-quality audio, hissing, distortion or compression artifacts in Windows, even when the same headphones or speakers sound fine on a phone.

This project was developed while troubleshooting a **UGREEN CM748 Bluetooth 5.4 USB adapter**, a **UGREEN HiTune Max5C (HP203)** headset, and a **Tribit XSound Go** Bluetooth speaker. The audio on an iPhone 11 sounded noticeably better than on the Windows PC.

After comparing behavior with an alternative A2DP driver and analyzing the BARROT driver's behavior in Ghidra, Wireshark and USBPcap, two configurable registry parameters were identified: `MBP` and `AMTU`.

The script automatically finds the BARROT filter driver attached to a present USB Bluetooth adapter, checks known binary signatures, and optionally adjusts these parameters.

### What it does

- Identifies the currently installed BARROT Bluetooth filter driver, without requiring a specific USB VID/PID or version number.
- Checks known x64 driver routines, their call targets, the initialization sequence and an embedded firmware-patch fingerprint before making any registry changes.
- Offers a read-only compatibility check and a separate, explicit write mode.
- Supports independent SBC, AAC and aptX Classic settings, subject to the AMTU packing rules below.
- Saves a registry backup of exactly the affected values before applying changes.
- Uses the existing Windows Bluetooth stack and BARROT driver.
- Automatically displays messages in Portuguese when the Windows UI language is Portuguese, with English as the fallback for other languages.

The script does **not** install software, replace driver files, flash firmware, download anything, unlock unsupported codecs or require a background application.

> [!IMPORTANT]
> This is an experimental, unofficial utility. A matching binary fingerprint is not a guarantee of compatibility with every hardware or firmware revision. The full script has been tested on one physical adapter with Windows 11 x64 and Windows PowerShell 5.1. If audio or connectivity becomes unstable, restore the backup.

### Compatibility

| BARROT driver | Driver package version examined | Status |
|---|---|---|
| `brbtusb.sys` (Bluetooth 5.0) | 21.46.25.278 | Static analysis only |
| `brbtusb_54.sys` (Bluetooth 5.4) | 17.55.6.566 | Full script and registry restoration tested on UGREEN CM748 |
| `brbtusb_60.sys` (Bluetooth 6.0) | 11.8.41.844 | Static analysis only |

BARROT adapters may be sold under different brands, including UGREEN, Baseus and generic labels. Some Baseus BA04 revisions use BARROT hardware. Not every adapter from these brands or product revisions necessarily uses the same chipset.

Examples of BARROT hardware IDs found in driver packages:

- `USB\VID_33FA&PID_0001`
- `USB\VID_33FA&PID_0010`
- `USB\VID_33FA&PID_0012`
- `USB\VID_33FA&PID_0013`
- `USB\VID_33FA&PID_0014`

The script does not rely on this list. It can also recognize another driver version when its checked routines and embedded patch match the known fingerprints. A recompiled or otherwise modified driver may be rejected even if it is functionally compatible. If the check fails, do not try to bypass it.

### Requirements

- Windows with an x64 BARROT Bluetooth driver. Use Windows PowerShell 5.1, as tested on Windows 11 x64.
- One connected BARROT USB Bluetooth adapter.
- Administrator privileges.

### Quick start

1. Download [barrot-audio.ps1](./barrot-audio.ps1) from this repository. Open and review the plain-text script before running it.
2. Open **Windows PowerShell as administrator**, then change to the folder where you saved it. For example:

   ```powershell
   cd "$env:USERPROFILE\Downloads"
   ```

3. If Windows blocks the execution of the reviewed script, allow it for the current PowerShell session and unblock only that file:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
   Unblock-File -LiteralPath .\barrot-audio.ps1
   ```

   The execution-policy setting applies only to the current session. Do not change system-wide execution policy or bypass organizational Group Policy restrictions. See [PowerShell execution policies](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-5.1).

#### Step 1 — Check compatibility (read-only)

```powershell
.\barrot-audio.ps1 -Check
```

The script should recognize `AMTU`, `MBP`, the HCI command routine and embedded patch, followed by a message confirming that the static check passed and no settings were changed. Messages are displayed automatically in Portuguese or English according to the Windows display language. No language configuration is required.

#### Step 2 — Apply the suggested experimental settings

```powershell
.\barrot-audio.ps1 -Apply -SBC 76 -AAC 885 -AptX 885
```

The script repeats all compatibility checks, creates a backup and verifies the registry values after writing. The expected result is:

```text
MBP    AMTU
---    --------
 76    58000245
```

Unplug and reconnect the USB Bluetooth adapter, reconnect your headphones or speaker and test audio playback. The driver reads the settings again on initialization. They remain in the registry across normal reboots; driver updates or reinstalls may reset or change them.

#### Customize individual codecs

You may omit settings that you do not want to change:

```powershell
.\barrot-audio.ps1 -Apply -SBC 76
.\barrot-audio.ps1 -Apply -AAC 885
.\barrot-audio.ps1 -Apply -AptX 885
```

These are separate examples, not three mandatory commands.

AAC and aptX share a single packed registry value. To change just one of them, an existing AMTU with both fields within the script's accepted range is required. Otherwise, specify `-AAC` and `-AptX` together. Every successful edit produces a new backup.

### What the settings mean

| Option | Registry parameter | Meaning | Suggested value | Range accepted by this script |
|---|---|---|---:|---|
| `-SBC` | `MBP` | SBC bitpool limit | 76 | 2–76, excluding 30 |
| `-AAC` | `AMTU` (low 16 bits) | AAC MTU in bytes | 885 | 400–885 |
| `-AptX` | `AMTU` (high 16 bits) | aptX Classic MTU in bytes | 885 | 400–885 |

`MBP` is related to the SBC bitpool limit. A higher negotiated bitpool can reduce compression artifacts. The value 30 is excluded because the known driver routine treats it specially and does not send the corresponding command in that case.

`AMTU` packs two 16-bit Maximum Transmission Unit (MTU) limits:

```text
AMTU = AAC + (aptX × 65536)
AMTU = 885 + (885 × 65536) = 58000245
```

MTU is measured in **bytes**, not kbps. It is not the codec bitrate, and the suggested numbers are experimental limits, not guaranteed or necessarily optimal values. The script's permitted ranges are deliberately conservative; they are not claims about absolute hardware limits.

Actual audio quality and negotiated settings depend on the Windows Bluetooth stack, driver, chipset, firmware, radio conditions and the connected audio device. Increasing the limit does not force a particular bitrate or enable AAC, aptX, LDAC or other codecs on devices that do not support them. These registry settings apply to the driver service, not one specific headset or speaker.

### Where the settings are stored

```text
HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\<driver>\Parameters
```

For example:

```text
HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\brbtusb_54\Parameters
```

The script creates or updates DWORD values named `MBP` and `AMTU`, using only the settings explicitly requested with `-Apply`. It backs up the prior value (or its absence) before writing.

### Restore the previous settings

The script prints the path to a timestamped `.reg` backup in your Windows user folder. Keep the **first backup** to return to your original pre-test settings.

Open PowerShell as administrator and import the appropriate backup:

```powershell
reg.exe import "C:\path\to\your\BARROT-backup.reg"
```

Replace the example path with the *exact* path printed by the script. Reconnect the adapter after restoring.

Each backup restores only the values affected by that particular run, including deleting values that did not exist before. To undo a series of selective changes, restore the relevant backups in reverse chronological order, or restore a backup that includes all affected settings.

### Test results

**Tested configuration**

- UGREEN CM748 Bluetooth 5.4 USB adapter (BARROT)
- USB hardware ID: `USB\VID_33FA&PID_0010&REV_8891`
- Driver: `brbtusb_54.sys`, version 17.55.6.566
- Windows 11 x64 / Windows PowerShell 5.1
- UGREEN HiTune Max5C (HP203); Tribit XSound Go was also affected by the original audio-quality issue.

Preliminary troubleshooting observations on the headset, before the final script was packaged:

| Measurement | Before | After experimental adjustments |
|---|---:|---:|
| Negotiated SBC bitpool | 27 | 38 |
| SBC bitrate | 189 kbps | 254 kbps |
| AAC average payload bitrate (USB captures) | ~91 kbps | ~134 kbps |
| Negotiated AAC MTU | 440 bytes | Up to 679 bytes |

The AAC captures were not controlled recordings of identical audio content, and their measured payload rates are illustrative, not an objective audio-quality benchmark. The audible reduction in distortion was reported by the project author. The final suggested values (76 / 885 / 885) are registry limits and were verified as written; they are not the negotiated bitpool or bitrate shown in the table.

The following script functions were also tested successfully on the CM748: read-only check, applying all three options, modifying each option separately while preserving the others, creating a backup and restoring previous values. The localized read-only check was also confirmed in both Portuguese and a simulated English UI culture on the same Windows PC. Actual aptX audio playback has **not** been tested; the aptX test confirmed only the registry field and its restoration.

### Contributing

If you try the script on another BARROT adapter, please open an issue using the repository's **Issues** tab and include:

- Brand, exact adapter model and USB hardware ID.
- Windows version, BARROT driver name and version.
- Whether the read-only check passed.
- Headphone/speaker model, active codec and audio behavior before/after applying settings.
- Any disconnects, audio dropouts or restoration issues.

Please redact personal information, including your Windows user-folder name, Bluetooth addresses and paired-device identifiers. Do not upload proprietary driver binaries, firmware, or unredacted packet captures.

### References

- [Microsoft Update Catalog — BARROT Bluetooth drivers](https://www.catalog.update.microsoft.com/Search.aspx?q=Barrot+Bluetooth)
- [Microsoft Learn — Device lower-level filter drivers](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/devpkey-device-lowerfilters)
- [Ghidra](https://github.com/NationalSecurityAgency/ghidra)
- [Wireshark](https://www.wireshark.org/)
- [USBPcap](https://desowin.org/usbpcap/)
- [Bluetooth Audio Utility](https://bluetoothaudioutility.com/) — optional for monitoring codec and bitrate.
- [Bluetooth Goodies — Alternative A2DP Driver](https://www.bluetoothgoodies.com/a2dp/) — an alternative product, not required by this utility.
- [Discussion of a BARROT chipset in a Baseus BA04 adapter](https://github.com/morrownr/USB-WiFi/issues/654)

This is an independent community project, not affiliated with or endorsed by BARROT, UGREEN, Baseus, Tribit, Microsoft or Bluetooth Goodies.

---

## Português (Brasil)

### Por que este projeto existe?

Alguns adaptadores Bluetooth USB com chipset BARROT podem apresentar áudio de baixa qualidade, chiados, distorções e artefatos de compressão no Windows, mesmo quando o mesmo fone ou caixa de som funciona bem no celular.

O projeto surgiu durante a investigação de um **adaptador USB UGREEN CM748 Bluetooth 5.4**, um fone **UGREEN HiTune Max5C (HP203)** e uma caixa de som **Tribit XSound Go**. No iPhone 11, o áudio era perceptivelmente melhor do que no computador com Windows.

Depois de comparar o comportamento com um driver A2DP alternativo e analisar o driver da BARROT usando Ghidra, Wireshark e USBPcap, foram identificados dois parâmetros configuráveis no Registro: `MBP` e `AMTU`.

O script identifica automaticamente o driver de filtro BARROT associado a um adaptador USB Bluetooth conectado, verifica assinaturas conhecidas do código e permite personalizar esses parâmetros.

### O que o script faz?

- Identifica o driver de filtro Bluetooth BARROT instalado, sem exigir um VID/PID ou número de versão específico.
- Verifica rotinas conhecidas do driver x64, os destinos das chamadas, a sequência de inicialização e a assinatura de um patch de firmware incorporado antes de alterar o Registro.
- Oferece um modo de verificação somente leitura e um modo de aplicação explícito.
- Permite configurar SBC, AAC e aptX Classic individualmente, respeitando as regras do AMTU explicadas abaixo.
- Cria um backup dos valores afetados antes de aplicar as alterações.
- Utiliza a pilha Bluetooth do Windows e o driver BARROT já instalado.
- Exibe automaticamente as mensagens em português quando esse é o idioma de exibição do Windows, e em inglês para os demais idiomas.

O script **não** instala programas, substitui arquivos de driver, grava firmware, baixa arquivos, desbloqueia codecs sem suporte ou exige um aplicativo em segundo plano.

> [!IMPORTANT]
> Esta é uma ferramenta experimental e não oficial. A correspondência das assinaturas binárias não garante compatibilidade com todas as revisões de hardware ou firmware. O script completo foi testado em um único adaptador físico no Windows 11 x64 com Windows PowerShell 5.1. Se surgirem instabilidades no áudio ou na conexão, restaure o backup.

### Compatibilidade

| Driver BARROT | Versão do pacote analisado | Situação |
|---|---|---|
| `brbtusb.sys` (Bluetooth 5.0) | 21.46.25.278 | Apenas análise estática |
| `brbtusb_54.sys` (Bluetooth 5.4) | 17.55.6.566 | Script completo e restauração do Registro testados no UGREEN CM748 |
| `brbtusb_60.sys` (Bluetooth 6.0) | 11.8.41.844 | Apenas análise estática |

Adaptadores BARROT podem ser vendidos sob diferentes marcas, incluindo UGREEN, Baseus e marcas genéricas. Algumas revisões do Baseus BA04 utilizam hardware BARROT. Nem todos os modelos ou revisões dessas marcas necessariamente utilizam o mesmo chipset.

Alguns identificadores de hardware BARROT encontrados nos pacotes de driver:

- `USB\VID_33FA&PID_0001`
- `USB\VID_33FA&PID_0010`
- `USB\VID_33FA&PID_0012`
- `USB\VID_33FA&PID_0013`
- `USB\VID_33FA&PID_0014`

O script não depende dessa lista. Ele também pode reconhecer outras versões do driver quando as rotinas verificadas e o patch incorporado correspondem às assinaturas conhecidas. Drivers recompilados ou modificados podem ser rejeitados mesmo que sejam funcionalmente compatíveis. Se a verificação falhar, não tente contorná-la.

### Requisitos

- Windows com driver BARROT x64. Utilize o Windows PowerShell 5.1, conforme testado no Windows 11 x64.
- Um adaptador Bluetooth USB BARROT conectado.
- Permissões de administrador.

### Como utilizar

1. Baixe o arquivo [barrot-audio.ps1](./barrot-audio.ps1) deste repositório. Abra e confira o código-fonte em texto antes de executá-lo.
2. Abra o **Windows PowerShell como administrador** e navegue até a pasta em que salvou o arquivo. Por exemplo:

   ```powershell
   cd "$env:USERPROFILE\Downloads"
   ```

3. Caso o Windows bloqueie a execução do script já conferido, permita a execução na sessão atual do PowerShell e desbloqueie somente esse arquivo:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
   Unblock-File -LiteralPath .\barrot-audio.ps1
   ```

   A mudança na política de execução vale apenas para a sessão atual. Não altere a política de execução do sistema inteiro nem contorne restrições impostas por políticas de grupo. Consulte a [documentação do PowerShell](https://learn.microsoft.com/pt-br/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-5.1).

#### Passo 1 — Verificar a compatibilidade (somente leitura)

```powershell
.\barrot-audio.ps1 -Check
```

O script deverá reconhecer `AMTU`, `MBP`, a rotina de comando HCI e o patch incorporado, seguido das mensagens de aprovação da verificação estática e de que nenhuma configuração foi alterada. As mensagens são exibidas automaticamente em português ou inglês, de acordo com o idioma de exibição do Windows. Não é necessário configurar o idioma.

#### Passo 2 — Aplicar a configuração experimental sugerida

```powershell
.\barrot-audio.ps1 -Apply -SBC 76 -AAC 885 -AptX 885
```

O script repete todas as verificações, cria um backup e confere os valores gravados no Registro. O resultado esperado é:

```text
MBP    AMTU
---    --------
 76    58000245
```

Retire e reconecte o adaptador Bluetooth USB, conecte novamente seu fone ou caixa de som e teste a reprodução de áudio. O driver lê as configurações durante a inicialização. Elas permanecem no Registro após reinicializações normais, mas atualizações ou reinstalações do driver podem redefini-las ou alterar seu comportamento.

#### Personalizar os codecs individualmente

Você pode omitir os valores que não deseja modificar:

```powershell
.\barrot-audio.ps1 -Apply -SBC 76
.\barrot-audio.ps1 -Apply -AAC 885
.\barrot-audio.ps1 -Apply -AptX 885
```

Esses são exemplos independentes, e não três comandos obrigatórios.

AAC e aptX compartilham um único valor no Registro. Para modificar somente um deles, é necessário que já exista um AMTU com os dois campos dentro do intervalo aceito pelo script. Caso contrário, informe `-AAC` e `-AptX` juntos. Cada alteração bem-sucedida gera um novo backup.

### O que significa cada parâmetro?

| Opção | Parâmetro do Registro | Significado | Valor sugerido | Intervalo aceito pelo script |
|---|---|---|---:|---|
| `-SBC` | `MBP` | Limite de bitpool do SBC | 76 | 2–76, exceto 30 |
| `-AAC` | `AMTU` (16 bits inferiores) | MTU do AAC em bytes | 885 | 400–885 |
| `-AptX` | `AMTU` (16 bits superiores) | MTU do aptX Classic em bytes | 885 | 400–885 |

O `MBP` está relacionado ao limite de bitpool do codec SBC. Um bitpool negociado maior pode reduzir os artefatos decorrentes da compressão. O valor 30 foi excluído porque a rotina conhecida trata esse valor de maneira especial e não envia o comando correspondente nesse caso.

O `AMTU` combina dois limites de MTU (Maximum Transmission Unit) de 16 bits:

```text
AMTU = AAC + (aptX × 65536)
AMTU = 885 + (885 × 65536) = 58000245
```

O MTU é medido em **bytes**, não em kbps. Ele não é o bitrate do codec, e os valores sugeridos são limites experimentais: não são garantidos nem necessariamente ideais para todos os dispositivos. Os intervalos aceitos pelo script são deliberadamente conservadores e não representam os limites absolutos do hardware.

A qualidade final e os parâmetros efetivamente negociados dependem da pilha Bluetooth do Windows, do driver, chipset, firmware, condições do sinal e dispositivo de áudio conectado. Aumentar um limite não força determinado bitrate nem habilita AAC, aptX, LDAC ou outros codecs em aparelhos sem suporte. As configurações do Registro valem para o serviço do driver, não para um único fone ou caixa de som.

### Onde as configurações ficam armazenadas?

```text
HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\<driver>\Parameters
```

Por exemplo:

```text
HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\brbtusb_54\Parameters
```

O script cria ou atualiza os valores DWORD `MBP` e `AMTU` de acordo com as opções explicitamente solicitadas em `-Apply`. Antes de gravar, registra o valor anterior (ou sua inexistência) no backup.

### Como restaurar as configurações anteriores?

O script informa o caminho de um backup `.reg` com data e horário na sua pasta de usuário do Windows. Guarde o **primeiro backup** para retornar aos valores anteriores aos testes.

Abra o PowerShell como administrador e importe o backup apropriado:

```powershell
reg.exe import "C:\caminho\para\seu\BARROT-backup.reg"
```

Substitua o caminho do exemplo pelo caminho *exato* exibido pelo script. Reconecte o adaptador após a restauração.

Cada backup restaura apenas os valores afetados naquela execução, incluindo a exclusão dos parâmetros que não existiam antes. Para desfazer uma sequência de alterações individuais, restaure os backups relevantes em ordem cronológica inversa ou utilize um backup que inclua todos os valores afetados.

### Resultados dos testes

**Equipamento testado**

- Adaptador USB UGREEN CM748 Bluetooth 5.4 (BARROT).
- Hardware ID: `USB\VID_33FA&PID_0010&REV_8891`.
- Driver: `brbtusb_54.sys`, versão 17.55.6.566.
- Windows 11 x64 / Windows PowerShell 5.1.
- UGREEN HiTune Max5C (HP203); a Tribit XSound Go também apresentava o problema original de qualidade de áudio.

Resultados observados no fone durante a investigação, antes do empacotamento do script final:

| Informação | Antes | Depois dos ajustes experimentais |
|---|---:|---:|
| Bitpool negociado no SBC | 27 | 38 |
| Bitrate do SBC | 189 kbps | 254 kbps |
| Bitrate médio do payload AAC (capturas USB) | ~91 kbps | ~134 kbps |
| MTU negociado para AAC | 440 bytes | Até 679 bytes |

As capturas de AAC não foram gravações controladas de trechos idênticos e os bitrates medidos são ilustrativos, não um teste objetivo de qualidade sonora. A redução perceptível das distorções foi relatada pelo autor. Os valores sugeridos no script final (76 / 885 / 885) são limites no Registro e tiveram sua gravação verificada; não são o bitpool ou bitrate negociados da tabela.

Também foram testadas com sucesso as seguintes funções do script no CM748: verificação somente leitura, aplicação dos três parâmetros, alteração de cada opção individualmente sem modificar as demais, criação de backup e restauração dos valores anteriores. O modo de verificação somente leitura da versão bilíngue também foi confirmado em português e com o idioma de interface inglês simulado no mesmo computador. A reprodução real de áudio aptX **ainda não foi testada**; o teste de aptX confirmou apenas a alteração do campo no Registro e sua restauração.

### Como contribuir?

Se testar em outro adaptador BARROT, abra uma issue na aba **Issues** do repositório, informando:

- Marca, modelo exato e hardware ID do adaptador.
- Versão do Windows e nome e versão do driver BARROT.
- Se a verificação somente leitura foi aprovada.
- Modelo do fone/caixa de som, codec ativo e comportamento do áudio antes e depois da alteração.
- Eventuais desconexões, travamentos ou problemas na restauração.

Remova informações pessoais, incluindo o nome da sua pasta de usuário, endereços Bluetooth e identificadores de dispositivos pareados. Não envie arquivos de driver ou firmware proprietários nem capturas de tráfego sem anonimização.

### Referências

- [Microsoft Update Catalog — drivers BARROT Bluetooth](https://www.catalog.update.microsoft.com/Search.aspx?q=Barrot+Bluetooth)
- [Microsoft Learn — drivers de filtro do dispositivo](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/devpkey-device-lowerfilters)
- [Ghidra](https://github.com/NationalSecurityAgency/ghidra)
- [Wireshark](https://www.wireshark.org/)
- [USBPcap](https://desowin.org/usbpcap/)
- [Bluetooth Audio Utility](https://bluetoothaudioutility.com/) — opcional para monitorar o codec e o bitrate.
- [Bluetooth Goodies — Alternative A2DP Driver](https://www.bluetoothgoodies.com/a2dp/) — produto alternativo, não exigido por esta ferramenta.
- [Discussão sobre chipset BARROT em adaptador Baseus BA04](https://github.com/morrownr/USB-WiFi/issues/654)

Este é um projeto independente da comunidade, sem vínculo ou endosso de BARROT, UGREEN, Baseus, Tribit, Microsoft ou Bluetooth Goodies.
