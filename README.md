<h1 align="center">Diagnostico-PC</h1>

<p align="center">
  <img alt="PowerShell" src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square">
  <img alt="plataforma" src="https://img.shields.io/badge/plataforma-Windows%2010%20%2F%2011-0078D4?style=flat-square">
  <img alt="modo" src="https://img.shields.io/badge/modo-somente%20leitura-2EA043?style=flat-square">
  <img alt="dependencias" src="https://img.shields.io/badge/depend%C3%AAncias-nenhuma-F2B544?style=flat-square">
</p>

<p align="center"><b>Um relatório de saúde e inventário de um PC Windows, direto no terminal.</b><br>
Um arquivo, nada para instalar, nada é alterado no computador.</p>

---

## O que é

O **Diagnostico-PC** é um script de PowerShell que lê o computador onde roda e entrega duas coisas:

1. **Inventário:** o que é essa máquina (número de série, placa-mãe, BIOS, memória, adaptadores de rede, portas abertas, contas locais, programas instalados).
2. **Diagnóstico:** como ela está (sistema, hardware, disco, rede, segurança, estabilidade, desempenho e bateria), com uma nota de 0 a 100 por área e uma lista do que fazer, do mais urgente ao menos.

Ele só **lê**. Não instala, não apaga e não muda configuração.

## Como usar

Baixe o `Diagnostico.ps1` (e, se quiser, o `Iniciar.bat`) e use um dos jeitos:

**Duplo clique:** abra o `Iniciar.bat`. Ele chama o PowerShell sem precisar mexer na política de execução.

**Pelo terminal:**

```powershell
powershell -ExecutionPolicy Bypass -File .\Diagnostico.ps1
```

**Com a lista completa de programas instalados:**

```powershell
powershell -ExecutionPolicy Bypass -File .\Diagnostico.ps1 -Software
```

Para o resultado completo, abra o PowerShell como **Administrador**. Sem isso o script não quebra: os itens que precisam de permissão aparecem como `nao foi possivel verificar` e ficam de fora da nota.

## O que ele verifica

| Área | O que olha | Quando avisa |
|---|---|---|
| **Sistema** | Versão do Windows, tempo ligado, última atualização, reinício pendente, Secure Boot, TPM | 30+ dias sem reiniciar; atualização com 45+ dias (atenção) ou 90+ (crítico) |
| **Hardware** | CPU e uso, RAM e uso, GPU, dispositivos com driver em erro | CPU 70%+ ou 90%+; RAM 80%+ ou 90%+; menos de 8 GB |
| **Disco** | Saúde do disco, espaço livre por volume, BitLocker | Menos de 20% livre (atenção) ou 10% (crítico); disco em `Warning` ou `Unhealthy` |
| **Rede** | Adaptadores, ping no gateway e na internet, tempo de DNS | Gateway acima de 20 ms; internet acima de 150 ms ou sem resposta; DNS acima de 500 ms |
| **Segurança** | Defender, definições de antivírus, firewall, UAC, administradores locais, RDP, SMBv1 | Defender ou firewall desligados; SMBv1 ligado; RDP habilitado |
| **Estabilidade** | Desligamentos inesperados, telas azuis, erros do log, programas que travam, serviços parados (últimos 7 dias) | 3+ desligamentos inesperados; qualquer tela azul |
| **Desempenho** | Processos que mais usam memória, programas na inicialização | Mais de 20 programas na inicialização |
| **Bateria** | Carga e desgaste (só em notebooks) | Menos de 80% da capacidade original (atenção) ou 50% (crítico) |

### Inventário

Mostrado no começo do relatório e **fora da nota**:

| Bloco | O que mostra |
|---|---|
| Identificação | Nome, número de série, fabricante e modelo, domínio ou grupo de trabalho, usuário logado, data de instalação do Windows |
| Hardware | Placa-mãe, BIOS e data, pentes de RAM (tamanho e velocidade) |
| Rede | Cada adaptador físico com estado, MAC, velocidade e IP |
| Portas | Portas TCP escutando (fora do localhost) e o programa dono de cada uma |
| Compartilhamentos | Pastas compartilhadas na rede |
| Contas | Contas locais, se estão ativas e o último login |
| Software | Quantidade de programas instalados (lista completa com `-Software`) |

## Como a nota é calculada

Cada área começa com **100 pontos**:

- cada item `CRITICO` tira **25**;
- cada item `ATENCAO` tira **10**;
- itens `INFO` só informam e não contam.

A **nota geral** é a média das áreas. Esses pesos são uma escolha deste projeto, não um padrão oficial.

## Exemplo de saída

Os dados abaixo são fictícios.

```
  DIAGNOSTICO DO PC
  PC-EXEMPLO | 10/12/2026 20:45
  Modo somente leitura: nada no computador e alterado.

=== INVENTARIO =======================================================
  Nome               PC-EXEMPLO
  Numero de serie    XXXXXXXXXXXXXXX
  Dominio            grupo de trabalho WORKGROUP
  Pentes de RAM      2: 8,0 GB 5600 MHz + 8,0 GB 5600 MHz
  Programas          119 instalados (use -Software para listar)

=== DISCO ============================================================
  [OK     ] NVMe - SSD, 476,9 GB, saude: Healthy
  [OK     ] C: 146,3 GB livres de 447,2 GB (33% livre)

=== RESUMO ===========================================================
  Sistema       ##################..  90/100
  Disco         #################### 100/100
  Estabilidade  ################....  80/100

  NOTA GERAL: 96/100 - Saudavel

  O QUE FAZER (mais urgente primeiro):
  1. [ATENCAO] Hardware: RAM: 15,6 GB no total, 2,5 GB livre (84% em uso)
       -> Memoria quase cheia: pode causar lentidao.

  Total: 19 OK  |  3 atencao  |  0 critico(s)
```

## Como o código está organizado

Um único arquivo, `Diagnostico.ps1`, em blocos:

| Parte | Função |
|---|---|
| Base | `Add-Achado` registra e mostra cada resultado; `Invoke-Teste` roda um teste dentro de `try/catch`, para que uma falha de permissão não derrube o resto |
| Inventário | `Show-Inventario` |
| Áreas | `Test-Sistema`, `Test-Hardware`, `Test-Disco`, `Test-Rede`, `Test-Seguranca`, `Test-Estabilidade`, `Test-Desempenho`, `Test-Bateria` |
| Resumo | `Show-Resumo` calcula as notas e monta a lista do que fazer |

Os dados vêm de CIM/WMI, dos cmdlets nativos do Windows (`Get-PhysicalDisk`, `Get-NetAdapter`, `Get-WinEvent`...) e do registro. O script não depende de nenhum módulo externo.

## Limites conhecidos

- **Só Windows**, testado no Windows 11 em português do Brasil.
- **Não testado como Administrador:** Secure Boot, TPM, BitLocker e SMBv1 dependem desse modo.
- **Bateria:** alguns notebooks não informam a capacidade original, e o desgaste aparece como `nao foi possivel verificar`.
- **Um PC por vez.** O resultado aparece só na tela, não é exportado.
- Os limites de aviso (30 dias, 20% de disco, etc.) são valores deste projeto e podem ser ajustados no código.

## Próximos passos

- Exportar o resultado em JSON e CSV.
- Rodar em vários computadores da rede com `Invoke-Command`.
- Checagens de servidor: serviços críticos, certificados, backup.
