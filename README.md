<h1 align="center">Diagnóstico-PC</h1>

<p align="center">
  <img alt="PowerShell" src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square">
  <img alt="plataforma" src="https://img.shields.io/badge/plataforma-Windows%2010%20%2F%2011-0078D4?style=flat-square">
  <img alt="modo" src="https://img.shields.io/badge/modo-somente%20leitura-2EA043?style=flat-square">
  <img alt="dependencias" src="https://img.shields.io/badge/depend%C3%AAncias-nenhuma-F2B544?style=flat-square">
</p>

<p align="center"><b>Inventário e diagnóstico de um PC Windows, direto no terminal.</b><br>
Um arquivo, nada para instalar, nada é alterado.</p>

---

## O que é

Um script de PowerShell que lê o computador e mostra:

- **Inventário:** número de série, BIOS, memória, rede, portas abertas, contas locais e programas instalados.
- **Diagnóstico:** 8 áreas com nota de 0 a 100 e uma lista do que fazer, do mais urgente ao menos.

## Como usar

Dê duplo clique no `Iniciar.bat`, ou rode:

```powershell
powershell -ExecutionPolicy Bypass -File .\Diagnostico.ps1
```

Use `-Software` para listar todos os programas instalados. Abra o PowerShell como **Administrador** para o resultado completo: sem isso, os itens que exigem permissão aparecem como `nao foi possivel verificar` e ficam fora da nota.

## O que verifica

| Área | Itens |
|---|---|
| Sistema | Versão, tempo ligado, atualizações, reinício pendente, Secure Boot, TPM |
| Hardware | CPU, RAM, GPU, drivers com erro |
| Disco | Saúde, espaço livre, BitLocker |
| Rede | Adaptadores, gateway, internet, DNS |
| Segurança | Defender, firewall, UAC, administradores, RDP, SMBv1 |
| Estabilidade | Desligamentos inesperados, telas azuis, erros e travamentos dos últimos 7 dias |
| Desempenho | Processos mais pesados, programas na inicialização |
| Bateria | Carga e desgaste (só em notebooks) |

## Nota

Cada área começa com 100 pontos. Cada item `CRITICO` tira 25 e cada `ATENCAO` tira 10. A nota geral é a média das áreas. Os pesos e os limites de aviso são escolhas do projeto e podem ser ajustados no código.

## Exemplo de saída

Dados fictícios.

```
=== DISCO ============================================================
  [OK     ] Disco0 - SSD, 512,0 GB, saude: Healthy
  [OK     ] C: 200,0 GB livres de 400,0 GB (50% livre)

=== RESUMO ===========================================================
  Disco         #################### 100/100
  Estabilidade  ##################..  90/100

  NOTA GERAL: 95/100 - Saudavel

  O QUE FAZER (mais urgente primeiro):
  1. [ATENCAO] Hardware: RAM: 16,0 GB no total, 3,0 GB livre (81% em uso)
       -> Memoria quase cheia: pode causar lentidao.

  Total: 20 OK  |  2 atencao  |  0 critico(s)
```

## Limites

- Só Windows. Testado no Windows 11 em português, sem Administrador.
- Analisa um PC por vez e não exporta o resultado.
- Alguns notebooks não informam o desgaste da bateria.
