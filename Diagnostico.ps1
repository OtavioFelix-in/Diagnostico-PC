param([switch]$Software)

$ErrorActionPreference = 'Stop'

$script:Achados = New-Object System.Collections.Generic.List[object]
$script:Cores = @{ OK = 'Green'; ATENCAO = 'Yellow'; CRITICO = 'Red'; INFO = 'Gray' }

function Add-Achado {
    param(
        [string]$Area,
        [ValidateSet('OK', 'ATENCAO', 'CRITICO', 'INFO')][string]$Status,
        [string]$Mensagem,
        [string]$Dica = ''
    )
    $script:Achados.Add([pscustomobject]@{
            Area = $Area; Status = $Status; Mensagem = $Mensagem; Dica = $Dica
        })
    Write-Host ('  [{0}] ' -f $Status.PadRight(7)) -ForegroundColor $script:Cores[$Status] -NoNewline
    Write-Host $Mensagem
}

function Invoke-Teste {
    param([string]$Area, [string]$Nome, [scriptblock]$Bloco)
    try { & $Bloco }
    catch {
        Add-Achado $Area 'INFO' ("{0}: nao foi possivel verificar ({1})" -f $Nome, $_.Exception.Message.Trim())
    }
}

function Write-Titulo {
    param([string]$Texto)
    Write-Host ''
    Write-Host ('=== {0} ' -f $Texto).PadRight(70, '=') -ForegroundColor Cyan
}

function Write-Item {
    param([string]$Rotulo, [string]$Valor)
    Write-Host ('  {0,-18} ' -f $Rotulo) -ForegroundColor DarkGray -NoNewline
    Write-Host $Valor
}

function Show-Inventario {
    $a = 'Inventario'
    Write-Titulo 'INVENTARIO'

    Invoke-Teste $a 'Identificacao' {
        $cs = Get-CimInstance Win32_ComputerSystem
        $os = Get-CimInstance Win32_OperatingSystem
        $bios = Get-CimInstance Win32_BIOS
        $rede = if ($cs.PartOfDomain) { "dominio $($cs.Domain)" } else { "grupo de trabalho $($cs.Domain)" }
        Write-Item 'Nome' $env:COMPUTERNAME
        Write-Item 'Numero de serie' $bios.SerialNumber
        Write-Item 'Fabricante/Modelo' ("{0} {1}" -f $cs.Manufacturer, $cs.Model)
        Write-Item 'Dominio' $rede
        Write-Item 'Usuario logado' $cs.UserName
        Write-Item 'Windows instalado' ("{0:dd/MM/yyyy}" -f $os.InstallDate)
    }

    Invoke-Teste $a 'Placa-mae e BIOS' {
        $mb = Get-CimInstance Win32_BaseBoard
        $bios = Get-CimInstance Win32_BIOS
        Write-Item 'Placa-mae' ("{0} {1}" -f $mb.Manufacturer, $mb.Product)
        Write-Item 'BIOS' ("{0} {1} ({2:dd/MM/yyyy})" -f $bios.Manufacturer, $bios.SMBIOSBIOSVersion, $bios.ReleaseDate)
    }

    Invoke-Teste $a 'Memoria' {
        $pentes = @(Get-CimInstance Win32_PhysicalMemory)
        $detalhe = ($pentes | ForEach-Object { "{0} {1} MHz" -f (Format-Tamanho $_.Capacity), $_.ConfiguredClockSpeed }) -join ' + '
        Write-Item 'Pentes de RAM' ("{0}: {1}" -f $pentes.Count, $detalhe)
    }

    Invoke-Teste $a 'Adaptadores' {
        foreach ($n in Get-NetAdapter -Physical) {
            $ips = @(Get-NetIPAddress -InterfaceIndex $n.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress -join ','
            Write-Item $n.Name ("{0} | MAC {1} | {2} | IP {3}" -f $n.Status, $n.MacAddress, $n.LinkSpeed, $(if ($ips) { $ips } else { '-' }))
        }
    }

    Invoke-Teste $a 'Portas abertas' {
        $escuta = @(Get-NetTCPConnection -State Listen | Where-Object { $_.LocalAddress -notin '127.0.0.1', '::1' } | Sort-Object LocalPort -Unique)
        Write-Item 'Portas escutando' "$($escuta.Count) (exceto localhost)"
        foreach ($p in $escuta | Select-Object -First 10) {
            $dono = (Get-Process -Id $p.OwningProcess -ErrorAction SilentlyContinue).ProcessName
            Write-Item '' ("{0,-6} {1}" -f $p.LocalPort, $(if ($dono) { $dono } else { '?' }))
        }
    }

    Invoke-Teste $a 'Compartilhamentos' {
        $shares = @(Get-SmbShare | Where-Object { -not $_.Special })
        if ($shares.Count -eq 0) { Write-Item 'Compartilhamentos' 'nenhum' }
        else { foreach ($s in $shares) { Write-Item 'Compartilhamento' ("{0} -> {1}" -f $s.Name, $s.Path) } }
    }

    Invoke-Teste $a 'Usuarios' {
        foreach ($u in Get-LocalUser) {
            $ultimo = if ($u.LastLogon) { "{0:dd/MM/yyyy}" -f $u.LastLogon } else { 'nunca' }
            Write-Item 'Conta local' ("{0} | {1} | ultimo login: {2}" -f $u.Name, $(if ($u.Enabled) { 'ativa' } else { 'desativada' }), $ultimo)
        }
    }

    Invoke-Teste $a 'Software' {
        $chaves = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        $apps = @(Get-ItemProperty $chaves -ErrorAction SilentlyContinue | Where-Object DisplayName | Sort-Object DisplayName -Unique)
        Write-Item 'Programas' "$($apps.Count) instalados (use -Software para listar)"
        if ($Software) {
            foreach ($p in $apps) { Write-Item '' ("{0} {1}" -f $p.DisplayName, $p.DisplayVersion) }
        }
    }
}

function Test-Sistema {
    $a = 'Sistema'
    Write-Titulo 'SISTEMA'

    Invoke-Teste $a 'Windows' {
        $os = Get-CimInstance Win32_OperatingSystem
        Add-Achado $a 'INFO' ("{0} (build {1}) - {2}" -f $os.Caption, $os.BuildNumber, $os.OSArchitecture)

        $dias = [int](New-TimeSpan -Start $os.LastBootUpTime -End (Get-Date)).TotalDays
        if ($dias -ge 30) {
            Add-Achado $a 'ATENCAO' "Ligado ha $dias dias sem reiniciar" 'Reinicie o PC: varias correcoes so valem depois do reinicio.'
        }
        else { Add-Achado $a 'OK' "Ligado ha $dias dia(s)" }
    }

    Invoke-Teste $a 'Atualizacoes' {
        $ultima = Get-HotFix | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 1
        if (-not $ultima) {
            Add-Achado $a 'INFO' 'Nenhuma atualizacao (hotfix) encontrada'
            return
        }
        $idade = [int](New-TimeSpan -Start $ultima.InstalledOn -End (Get-Date)).TotalDays
        $msg = "Ultima atualizacao do Windows ha $idade dias ($($ultima.HotFixID))"
        if ($idade -gt 90) { Add-Achado $a 'CRITICO' $msg 'Rode o Windows Update: faltam correcoes de seguranca.' }
        elseif ($idade -gt 45) { Add-Achado $a 'ATENCAO' $msg 'Verifique o Windows Update.' }
        else { Add-Achado $a 'OK' $msg }
    }

    Invoke-Teste $a 'Reinicio pendente' {
        $pendente = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
        if ($pendente) { Add-Achado $a 'ATENCAO' 'Reinicio pendente' 'Reinicie para concluir as atualizacoes.' }
        else { Add-Achado $a 'OK' 'Sem reinicio pendente' }
    }

    Invoke-Teste $a 'Secure Boot' {
        if (Confirm-SecureBootUEFI) { Add-Achado $a 'OK' 'Secure Boot ativado' }
        else { Add-Achado $a 'ATENCAO' 'Secure Boot desativado' 'Ative na BIOS/UEFI.' }
    }

    Invoke-Teste $a 'TPM' {
        if (-not $ehAdmin) { throw 'precisa de Administrador' }
        $tpm = Get-Tpm
        if ($tpm.TpmPresent -and $tpm.TpmReady) { Add-Achado $a 'OK' 'TPM presente e pronto' }
        elseif ($tpm.TpmPresent) { Add-Achado $a 'ATENCAO' 'TPM presente, mas nao esta pronto' 'Inicialize o TPM (tpm.msc).' }
        else { Add-Achado $a 'ATENCAO' 'TPM nao encontrado' 'Necessario para BitLocker e Windows 11.' }
    }
}

function Format-Tamanho {
    param([double]$Bytes)
    if ($Bytes -ge 1TB) { return '{0:N1} TB' -f ($Bytes / 1TB) }
    if ($Bytes -ge 1GB) { return '{0:N1} GB' -f ($Bytes / 1GB) }
    return '{0:N0} MB' -f ($Bytes / 1MB)
}

function Test-Hardware {
    $a = 'Hardware'
    Write-Titulo 'HARDWARE'

    Invoke-Teste $a 'Computador' {
        $cs = Get-CimInstance Win32_ComputerSystem
        Add-Achado $a 'INFO' ("Modelo: {0} {1}" -f $cs.Manufacturer, $cs.Model)
    }

    Invoke-Teste $a 'CPU' {
        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        Add-Achado $a 'INFO' ("CPU: {0} ({1} nucleos, {2} threads)" -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
        $amostras = 1..3 | ForEach-Object { (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average; Start-Sleep -Milliseconds 400 }
        $uso = [int]($amostras | Measure-Object -Average).Average
        if ($uso -ge 90) { Add-Achado $a 'CRITICO' "Uso de CPU em $uso%" 'Veja os processos mais pesados na area Desempenho.' }
        elseif ($uso -ge 70) { Add-Achado $a 'ATENCAO' "Uso de CPU em $uso%" 'Veja os processos mais pesados na area Desempenho.' }
        else { Add-Achado $a 'OK' "Uso de CPU em $uso%" }
    }

    Invoke-Teste $a 'Memoria' {
        $os = Get-CimInstance Win32_OperatingSystem
        $total = $os.TotalVisibleMemorySize * 1KB
        $livre = $os.FreePhysicalMemory * 1KB
        $uso = [int]((($total - $livre) / $total) * 100)
        $msg = "RAM: {0} no total, {1} livre ({2}% em uso)" -f (Format-Tamanho $total), (Format-Tamanho $livre), $uso
        if ($uso -ge 90) { Add-Achado $a 'CRITICO' $msg 'Feche programas pesados ou instale mais memoria.' }
        elseif ($uso -ge 80) { Add-Achado $a 'ATENCAO' $msg 'Memoria quase cheia: pode causar lentidao.' }
        else { Add-Achado $a 'OK' $msg }
        if ($total -lt 8GB) { Add-Achado $a 'ATENCAO' ("Pouca RAM instalada ({0})" -f (Format-Tamanho $total)) 'O recomendado hoje e 8 GB ou mais.' }
    }

    Invoke-Teste $a 'GPU' {
        foreach ($g in Get-CimInstance Win32_VideoController) {
            Add-Achado $a 'INFO' ("GPU: {0} (driver {1})" -f $g.Name, $g.DriverVersion)
        }
    }

    Invoke-Teste $a 'Drivers' {
        $erro = @(Get-PnpDevice -PresentOnly | Where-Object Status -eq 'Error')
        if ($erro.Count -gt 0) {
            Add-Achado $a 'ATENCAO' ("{0} dispositivo(s) com erro: {1}" -f $erro.Count, (($erro | Select-Object -First 3 -ExpandProperty FriendlyName) -join ', ')) 'Atualize ou reinstale o driver.'
        }
        else { Add-Achado $a 'OK' 'Nenhum dispositivo com erro de driver' }
    }
}

function Test-Disco {
    $a = 'Disco'
    Write-Titulo 'DISCO'

    Invoke-Teste $a 'Saude' {
        foreach ($d in Get-PhysicalDisk) {
            $msg = "{0} - {1}, {2}, saude: {3}" -f $d.FriendlyName, $d.MediaType, (Format-Tamanho $d.Size), $d.HealthStatus
            if ($d.HealthStatus -eq 'Healthy') { Add-Achado $a 'OK' $msg }
            elseif ($d.HealthStatus -eq 'Warning') { Add-Achado $a 'ATENCAO' $msg 'Faca backup agora e acompanhe o disco.' }
            else { Add-Achado $a 'CRITICO' $msg 'Faca backup imediatamente: o disco pode falhar.' }
        }
    }

    Invoke-Teste $a 'Espaco livre' {
        foreach ($v in Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and $_.Size -gt 0 }) {
            $livre = [int](($v.SizeRemaining / $v.Size) * 100)
            $msg = "{0}: {1} livres de {2} ({3}% livre)" -f $v.DriveLetter, (Format-Tamanho $v.SizeRemaining), (Format-Tamanho $v.Size), $livre
            if ($livre -lt 10) { Add-Achado $a 'CRITICO' $msg 'Libere espaco: abaixo de 10% o Windows fica lento.' }
            elseif ($livre -lt 20) { Add-Achado $a 'ATENCAO' $msg 'Libere espaco (Limpeza de Disco).' }
            else { Add-Achado $a 'OK' $msg }
        }
    }

    Invoke-Teste $a 'BitLocker' {
        $bl = Get-BitLockerVolume | Where-Object VolumeType -eq 'OperatingSystem'
        if ($bl.ProtectionStatus -eq 'On') { Add-Achado $a 'OK' 'BitLocker ativo no disco do sistema' }
        else { Add-Achado $a 'ATENCAO' 'Disco do sistema sem criptografia' 'Ative o BitLocker se o PC guarda dados sensiveis.' }
    }
}

function Get-Latencia {
    param([string]$Destino)
    $r = Test-Connection -ComputerName $Destino -Count 3 -ErrorAction SilentlyContinue
    if (-not $r) { return $null }
    $tempos = $r | ForEach-Object { if ($null -ne $_.Latency) { $_.Latency } else { $_.ResponseTime } }
    return [int]($tempos | Measure-Object -Average).Average
}

function Test-Rede {
    $a = 'Rede'
    Write-Titulo 'REDE'
    $script:gateway = $null

    Invoke-Teste $a 'Adaptadores' {
        $configs = @(Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4Address })
        if ($configs.Count -eq 0) {
            Add-Achado $a 'CRITICO' 'Nenhum adaptador de rede ativo' 'Verifique cabo, Wi-Fi e driver da placa de rede.'
            return
        }
        foreach ($c in $configs) {
            Add-Achado $a 'INFO' ("{0}: IP {1}, gateway {2}, DNS {3}" -f $c.InterfaceAlias, $c.IPv4Address.IPAddress, ($c.IPv4DefaultGateway.NextHop -join ','), ($c.DNSServer.ServerAddresses -join ','))
        }
        $script:gateway = ($configs | Where-Object IPv4DefaultGateway | Select-Object -First 1).IPv4DefaultGateway.NextHop
    }

    Invoke-Teste $a 'Gateway' {
        if (-not $script:gateway) { return }
        $ms = Get-Latencia $script:gateway
        if ($null -eq $ms) { Add-Achado $a 'ATENCAO' "Gateway $($script:gateway) nao respondeu ao ping" 'Pode ser so bloqueio de ping; confira a internet abaixo.' }
        elseif ($ms -gt 20) { Add-Achado $a 'ATENCAO' "Gateway $($script:gateway) responde em $ms ms (alto)" 'Sinal Wi-Fi fraco ou rede local congestionada.' }
        else { Add-Achado $a 'OK' "Gateway $($script:gateway) responde em $ms ms" }
    }

    Invoke-Teste $a 'Internet' {
        $ms = Get-Latencia '1.1.1.1'
        if ($null -eq $ms) { Add-Achado $a 'CRITICO' 'Sem resposta da internet (1.1.1.1)' 'Verifique o roteador e o provedor.' }
        elseif ($ms -gt 150) { Add-Achado $a 'ATENCAO' "Internet responde em $ms ms (lenta)" 'Teste em outro horario ou outra rede.' }
        else { Add-Achado $a 'OK' "Internet responde em $ms ms" }
    }

    Invoke-Teste $a 'DNS' {
        $ms = [int](Measure-Command { $null = Resolve-DnsName 'www.microsoft.com' -Type A -DnsOnly }).TotalMilliseconds
        if ($ms -gt 500) { Add-Achado $a 'ATENCAO' "Resolucao de DNS demorou $ms ms" 'Teste outro servidor DNS (ex.: 1.1.1.1).' }
        else { Add-Achado $a 'OK' "DNS resolve nomes normalmente ($ms ms)" }
    }
}

function Test-Seguranca {
    $a = 'Seguranca'
    Write-Titulo 'SEGURANCA'

    Invoke-Teste $a 'Antivirus' {
        $mp = Get-MpComputerStatus
        if (-not $mp.AntivirusEnabled) { Add-Achado $a 'CRITICO' 'Windows Defender desativado' 'Ative o antivirus (ou confirme se ha outro instalado).' }
        elseif (-not $mp.RealTimeProtectionEnabled) { Add-Achado $a 'CRITICO' 'Protecao em tempo real desligada' 'Ligue em Seguranca do Windows.' }
        else { Add-Achado $a 'OK' 'Defender ativo com protecao em tempo real' }
        if ($mp.AntivirusSignatureAge -gt 7) { Add-Achado $a 'ATENCAO' "Definicoes do antivirus com $($mp.AntivirusSignatureAge) dias" 'Atualize as definicoes.' }
        else { Add-Achado $a 'OK' "Definicoes do antivirus em dia ($($mp.AntivirusSignatureAge) dia(s))" }
    }

    Invoke-Teste $a 'Firewall' {
        $off = @(Get-NetFirewallProfile | Where-Object { -not $_.Enabled })
        if ($off.Count -gt 0) { Add-Achado $a 'CRITICO' ("Firewall desligado em: {0}" -f ($off.Name -join ', ')) 'Ligue o Firewall do Windows.' }
        else { Add-Achado $a 'OK' 'Firewall ligado nos 3 perfis' }
    }

    Invoke-Teste $a 'UAC' {
        $uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').EnableLUA
        if ($uac -eq 1) { Add-Achado $a 'OK' 'UAC ativado' }
        else { Add-Achado $a 'CRITICO' 'UAC desativado' 'Reative o Controle de Conta de Usuario.' }
    }

    Invoke-Teste $a 'Administradores' {
        $admins = @(Get-LocalGroupMember -SID 'S-1-5-32-544')
        $msg = "{0} conta(s) no grupo Administradores: {1}" -f $admins.Count, ($admins.Name -join ', ')
        if ($admins.Count -gt 3) { Add-Achado $a 'ATENCAO' $msg 'Remova quem nao precisa (menor privilegio).' }
        else { Add-Achado $a 'INFO' $msg }
    }

    Invoke-Teste $a 'RDP' {
        $rdp = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server').fDenyTSConnections
        if ($rdp -eq 0) { Add-Achado $a 'ATENCAO' 'Area de Trabalho Remota (RDP) habilitada' 'Desative se nao usa, ou restrinja por firewall/VPN.' }
        else { Add-Achado $a 'OK' 'RDP desabilitado' }
    }

    Invoke-Teste $a 'SMBv1' {
        if ((Get-SmbServerConfiguration).EnableSMB1Protocol) { Add-Achado $a 'CRITICO' 'Protocolo SMBv1 habilitado (inseguro)' 'Desative o recurso SMB1Protocol.' }
        else { Add-Achado $a 'OK' 'SMBv1 desabilitado' }
    }
}

function Test-Estabilidade {
    $a = 'Estabilidade'
    $dias = 7
    Write-Titulo "ESTABILIDADE (ultimos $dias dias)"
    $inicio = (Get-Date).AddDays(-$dias)

    Invoke-Teste $a 'Desligamentos' {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41; StartTime = $inicio } -ErrorAction SilentlyContinue)
        if ($ev.Count -ge 3) { Add-Achado $a 'CRITICO' "$($ev.Count) desligamentos inesperados" 'Investigue fonte de energia, temperatura e drivers.' }
        elseif ($ev.Count -gt 0) { Add-Achado $a 'ATENCAO' "$($ev.Count) desligamento(s) inesperado(s)" 'Acompanhe se volta a acontecer.' }
        else { Add-Achado $a 'OK' 'Nenhum desligamento inesperado' }
    }

    Invoke-Teste $a 'Telas azuis' {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1001; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; StartTime = $inicio } -ErrorAction SilentlyContinue)
        if ($ev.Count -gt 0) { Add-Achado $a 'CRITICO' "$($ev.Count) tela(s) azul(is) registrada(s)" 'Atualize os drivers e analise o dump.' }
        else { Add-Achado $a 'OK' 'Nenhuma tela azul registrada' }
    }

    Invoke-Teste $a 'Erros do sistema' {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = $inicio } -MaxEvents 500 -ErrorAction SilentlyContinue)
        if ($ev.Count -eq 0) { Add-Achado $a 'OK' 'Nenhum erro no log do sistema'; return }
        $top = $ev | Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 3
        $resumo = ($top | ForEach-Object { "{0} (x{1})" -f $_.Name, $_.Count }) -join '; '
        $msg = "{0} erro(s) no log do sistema. Mais frequentes: {1}" -f $ev.Count, $resumo
        if ($ev.Count -gt 100) { Add-Achado $a 'ATENCAO' $msg 'Pesquise os eventos mais frequentes no Visualizador de Eventos.' }
        else { Add-Achado $a 'INFO' $msg }
    }

    Invoke-Teste $a 'Programas travando' {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000; ProviderName = 'Application Error'; StartTime = $inicio } -ErrorAction SilentlyContinue)
        if ($ev.Count -eq 0) { Add-Achado $a 'OK' 'Nenhum programa travou'; return }
        $apps = $ev | ForEach-Object { $_.Properties[0].Value } | Group-Object | Sort-Object Count -Descending | Select-Object -First 3
        $resumo = ($apps | ForEach-Object { "{0} (x{1})" -f $_.Name, $_.Count }) -join '; '
        $msg = "{0} falha(s) de programas: {1}" -f $ev.Count, $resumo
        if ($ev.Count -gt 10) { Add-Achado $a 'ATENCAO' $msg 'Atualize ou reinstale os programas que mais travam.' }
        else { Add-Achado $a 'INFO' $msg }
    }

    Invoke-Teste $a 'Servicos' {
        $parados = @(Get-CimInstance Win32_Service -Filter "StartMode='Auto' AND State<>'Running'")
        if ($parados.Count -eq 0) { Add-Achado $a 'OK' 'Todos os servicos automaticos estao rodando'; return }
        Add-Achado $a 'INFO' ("{0} servico(s) automatico(s) parado(s): {1}" -f $parados.Count, (($parados | Select-Object -First 5 -ExpandProperty DisplayName) -join ', '))
    }
}

function Test-Desempenho {
    $a = 'Desempenho'
    Write-Titulo 'DESEMPENHO'

    Invoke-Teste $a 'Processos' {
        foreach ($p in Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5) {
            Add-Achado $a 'INFO' ("{0,-28} {1}" -f $p.ProcessName, (Format-Tamanho $p.WorkingSet64))
        }
    }

    Invoke-Teste $a 'Inicializacao' {
        $n = @(Get-CimInstance Win32_StartupCommand).Count
        $msg = "$n programa(s) iniciam junto com o Windows"
        if ($n -gt 20) { Add-Achado $a 'ATENCAO' $msg 'Desative os desnecessarios no Gerenciador de Tarefas > Inicializar.' }
        else { Add-Achado $a 'OK' $msg }
    }
}

function Test-Bateria {
    $a = 'Bateria'
    $bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
    if (-not $bat) { return }
    Write-Titulo 'BATERIA'

    Invoke-Teste $a 'Carga' {
        Add-Achado $a 'INFO' ("Carga atual: {0}%" -f $bat.EstimatedChargeRemaining)
    }

    Invoke-Teste $a 'Desgaste' {
        $projeto = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData).DesignedCapacity
        $cheia = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity).FullChargedCapacity
        $saude = [int](($cheia / $projeto) * 100)
        $msg = "Saude da bateria: $saude% da capacidade original"
        if ($saude -lt 50) { Add-Achado $a 'CRITICO' $msg 'Bateria muito desgastada: considere trocar.' }
        elseif ($saude -lt 80) { Add-Achado $a 'ATENCAO' $msg 'Bateria desgastada: autonomia reduzida.' }
        else { Add-Achado $a 'OK' $msg }
    }
}

function Show-Resumo {
    Write-Titulo 'RESUMO'

    $notas = foreach ($grupo in ($script:Achados | Where-Object { $_.Area -notin 'Script', 'Inventario' } | Group-Object Area)) {
        $crit = @($grupo.Group | Where-Object Status -eq 'CRITICO').Count
        $aten = @($grupo.Group | Where-Object Status -eq 'ATENCAO').Count
        [pscustomobject]@{ Area = $grupo.Name; Nota = [Math]::Max(0, 100 - 25 * $crit - 10 * $aten) }
    }

    foreach ($n in $notas) {
        $cor = if ($n.Nota -ge 85) { 'Green' } elseif ($n.Nota -ge 60) { 'Yellow' } else { 'Red' }
        $barra = ('#' * [int]($n.Nota / 5)).PadRight(20, '.')
        Write-Host ('  {0,-13} ' -f $n.Area) -NoNewline
        Write-Host ('{0} {1,3}/100' -f $barra, $n.Nota) -ForegroundColor $cor
    }

    $geral = [int]($notas | Measure-Object Nota -Average).Average
    $cor = if ($geral -ge 85) { 'Green' } elseif ($geral -ge 60) { 'Yellow' } else { 'Red' }
    $veredito = if ($geral -ge 85) { 'Saudavel' } elseif ($geral -ge 60) { 'Precisa de atencao' } else { 'Situacao critica' }
    Write-Host ''
    Write-Host ("  NOTA GERAL: {0}/100 - {1}" -f $geral, $veredito) -ForegroundColor $cor

    $problemas = @($script:Achados | Where-Object { $_.Status -in 'CRITICO', 'ATENCAO' } | Sort-Object @{ Expression = { if ($_.Status -eq 'CRITICO') { 0 } else { 1 } } })
    Write-Host ''
    if ($problemas.Count -eq 0) {
        Write-Host '  Nenhum problema encontrado.' -ForegroundColor Green
        return
    }
    Write-Host '  O QUE FAZER (mais urgente primeiro):'
    $i = 1
    foreach ($p in $problemas) {
        Write-Host ('  {0}. ' -f $i) -NoNewline
        Write-Host ('[{0}] ' -f $p.Status) -ForegroundColor $script:Cores[$p.Status] -NoNewline
        Write-Host ('{0}: {1}' -f $p.Area, $p.Mensagem)
        if ($p.Dica) { Write-Host ('       -> {0}' -f $p.Dica) -ForegroundColor DarkGray }
        $i++
    }
}

$ehAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Write-Host ''
Write-Host '  DIAGNOSTICO DO PC' -ForegroundColor Cyan
Write-Host ('  {0} | {1:dd/MM/yyyy HH:mm}' -f $env:COMPUTERNAME, (Get-Date)) -ForegroundColor DarkGray
Write-Host '  Modo somente leitura: nada no computador e alterado.' -ForegroundColor DarkGray

if ($ehAdmin) { Add-Achado 'Script' 'INFO' 'Rodando como Administrador' }
else { Add-Achado 'Script' 'INFO' 'Sem Administrador: alguns testes serao pulados' }

Show-Inventario
Test-Sistema
Test-Hardware
Test-Disco
Test-Rede
Test-Seguranca
Test-Estabilidade
Test-Desempenho
Test-Bateria
Show-Resumo

$ok = @($script:Achados | Where-Object Status -eq 'OK').Count
$atencao = @($script:Achados | Where-Object Status -eq 'ATENCAO').Count
$critico = @($script:Achados | Where-Object Status -eq 'CRITICO').Count
Write-Host ''
Write-Host '  Total: ' -NoNewline
Write-Host ('{0} OK' -f $ok) -ForegroundColor Green -NoNewline
Write-Host '  |  ' -NoNewline
Write-Host ('{0} atencao' -f $atencao) -ForegroundColor Yellow -NoNewline
Write-Host '  |  ' -NoNewline
Write-Host ('{0} critico(s)' -f $critico) -ForegroundColor Red
Write-Host ''
Read-Host '  Pressione Enter para fechar'
