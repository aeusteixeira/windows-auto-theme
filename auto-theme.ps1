<#
    windows-auto-theme
    Alterna o tema claro/escuro do Windows conforme o nascer e o por do sol.

    Uso:
      .\auto-theme.ps1              aplica o tema correto para o horario atual
      .\auto-theme.ps1 -Status      mostra sol de hoje, tema atual e proxima virada
      .\auto-theme.ps1 -Install     registra a tarefa agendada
      .\auto-theme.ps1 -Uninstall   remove a tarefa agendada

    Sem acentos de proposito: o PowerShell 5.1 le arquivos sem BOM como ANSI
    e embaralharia os caracteres acentuados.
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$Status,
    [int]$IntervalMinutes = 10
)

$ErrorActionPreference = 'Stop'
$ScriptPath = $MyInvocation.MyCommand.Path
$ScriptDir = Split-Path -Parent $ScriptPath
$ConfigPath = Join-Path $ScriptDir 'config.json'
$LogPath = Join-Path $ScriptDir 'auto-theme.log'
$TaskName = 'WindowsAutoTheme'
$PersonalizeKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'

# ---------------------------------------------------------------- config ----

function Get-Config {
    if (-not (Test-Path $ConfigPath)) {
        throw "config.json nao encontrado em $ConfigPath"
    }
    $c = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($k in 'lat', 'lon') {
        if ($null -eq $c.$k) { throw "config.json: campo '$k' ausente" }
    }
    return $c
}

function Write-Log {
    param([string]$Message)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
    # mantem o log enxuto (ultimas 500 linhas)
    $lines = @(Get-Content $LogPath -Encoding UTF8)
    if ($lines.Count -gt 500) {
        Set-Content -Path $LogPath -Value $lines[-500..-1] -Encoding UTF8
    }
}

# ------------------------------------------------------------------- sol ----

# Equacao do nascer do sol (NOAA / Wikipedia "Sunrise equation").
# Longitude positiva a leste. Retorna DateTime no fuso local da maquina.
function Get-SunTimes {
    param(
        [double]$Lat,
        [double]$Lon,
        [datetime]$Date
    )

    $rad = [math]::PI / 180.0
    $deg = 180.0 / [math]::PI

    # dia juliano das 00:00 UTC da data pedida
    $utcMidnight = [datetime]::SpecifyKind($Date.Date, [System.DateTimeKind]::Utc)
    $unixDays = ($utcMidnight - [datetime]::SpecifyKind([datetime]'1970-01-01', [System.DateTimeKind]::Utc)).TotalDays
    $julian = $unixDays + 2440587.5

    # n = numero do dia solar medio desde 2000-01-01
    $n = [math]::Ceiling($julian - 2451545.0 + 0.0008)

    # J* = aproximacao do meio-dia solar
    $jStar = $n - ($Lon / 360.0)

    # anomalia media do Sol
    $M = (357.5291 + 0.98560028 * $jStar) % 360.0
    if ($M -lt 0) { $M += 360.0 }

    # equacao do centro
    $C = 1.9148 * [math]::Sin($M * $rad) +
         0.0200 * [math]::Sin(2 * $M * $rad) +
         0.0003 * [math]::Sin(3 * $M * $rad)

    # longitude ecliptica
    $lambda = ($M + $C + 180.0 + 102.9372) % 360.0
    if ($lambda -lt 0) { $lambda += 360.0 }

    # transito solar (meio-dia solar), em dia juliano
    $jTransit = 2451545.0 + $jStar + 0.0053 * [math]::Sin($M * $rad) - 0.0069 * [math]::Sin(2 * $lambda * $rad)

    # declinacao do Sol
    $sinDelta = [math]::Sin($lambda * $rad) * [math]::Sin(23.44 * $rad)
    $cosDelta = [math]::Cos([math]::Asin($sinDelta))

    # angulo horario, com -0.833 graus cobrindo refracao + raio do disco solar
    $cosOmega = ([math]::Sin(-0.833 * $rad) - [math]::Sin($Lat * $rad) * $sinDelta) /
                ([math]::Cos($Lat * $rad) * $cosDelta)

    # sol da meia-noite / noite polar: nao ha nascer ou por
    if ($cosOmega -gt 1) { return [pscustomobject]@{ Sunrise = $null; Sunset = $null; PolarNight = $true; MidnightSun = $false } }
    if ($cosOmega -lt -1) { return [pscustomobject]@{ Sunrise = $null; Sunset = $null; PolarNight = $false; MidnightSun = $true } }

    $omega = [math]::Acos($cosOmega) * $deg

    $jRise = $jTransit - ($omega / 360.0)
    $jSet = $jTransit + ($omega / 360.0)

    $toLocal = {
        param($jd)
        $unix = ($jd - 2440587.5) * 86400.0
        ([datetime]::SpecifyKind([datetime]'1970-01-01', [System.DateTimeKind]::Utc)).AddSeconds($unix).ToLocalTime()
    }

    return [pscustomobject]@{
        Sunrise     = (& $toLocal $jRise)
        Sunset      = (& $toLocal $jSet)
        PolarNight  = $false
        MidnightSun = $false
    }
}

# ----------------------------------------------------------------- tema -----

function Get-CurrentTheme {
    $v = Get-ItemProperty -Path $PersonalizeKey -Name 'AppsUseLightTheme' -ErrorAction SilentlyContinue
    if ($null -eq $v) { return 'desconhecido' }
    if ($v.AppsUseLightTheme -eq 1) { return 'claro' } else { return 'escuro' }
}

# Avisa os apps abertos que o tema mudou. Sem isso o Explorer atualiza,
# mas apps Win32 abertos so pegam a mudanca quando reiniciam.
function Send-ThemeBroadcast {
    if (-not ('AutoTheme.Native' -as [type])) {
        Add-Type -Namespace 'AutoTheme' -Name 'Native' -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd, uint Msg, IntPtr wParam, string lParam,
    uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
    }
    $HWND_BROADCAST = [IntPtr]0xffff
    $WM_SETTINGCHANGE = 0x001A
    $SMTO_ABORTIFHUNG = 0x0002
    $result = [UIntPtr]::Zero
    [void][AutoTheme.Native]::SendMessageTimeout(
        $HWND_BROADCAST, $WM_SETTINGCHANGE, [IntPtr]::Zero,
        'ImmersiveColorSet', $SMTO_ABORTIFHUNG, 1000, [ref]$result)
}

function Set-WindowsTheme {
    param(
        [ValidateSet('claro', 'escuro')]
        [string]$Theme,
        [bool]$AlsoSystem = $true
    )

    $value = if ($Theme -eq 'claro') { 1 } else { 0 }

    if (-not (Test-Path $PersonalizeKey)) {
        New-Item -Path $PersonalizeKey -Force | Out-Null
    }
    Set-ItemProperty -Path $PersonalizeKey -Name 'AppsUseLightTheme' -Value $value -Type DWord
    if ($AlsoSystem) {
        Set-ItemProperty -Path $PersonalizeKey -Name 'SystemUsesLightTheme' -Value $value -Type DWord
    }
    Send-ThemeBroadcast
}

# --------------------------------------------------------------- aplicar ----

function Get-DesiredTheme {
    param($Config, [datetime]$Now)

    $sun = Get-SunTimes -Lat $Config.lat -Lon $Config.lon -Date $Now

    if ($sun.MidnightSun) { return [pscustomobject]@{ Theme = 'claro'; Sun = $sun } }
    if ($sun.PolarNight) { return [pscustomobject]@{ Theme = 'escuro'; Sun = $sun } }

    $riseOffset = if ($null -ne $Config.sunriseOffsetMin) { [int]$Config.sunriseOffsetMin } else { 0 }
    $setOffset = if ($null -ne $Config.sunsetOffsetMin) { [int]$Config.sunsetOffsetMin } else { 0 }

    $rise = $sun.Sunrise.AddMinutes($riseOffset)
    $set = $sun.Sunset.AddMinutes($setOffset)

    $theme = if ($Now -ge $rise -and $Now -lt $set) { 'claro' } else { 'escuro' }
    return [pscustomobject]@{ Theme = $theme; Sun = $sun; Rise = $rise; Set = $set }
}

function Invoke-Apply {
    $config = Get-Config

    if ($config.enabled -eq $false) {
        Write-Log 'desativado no config.json, nada a fazer'
        return
    }

    $now = Get-Date
    $want = Get-DesiredTheme -Config $config -Now $now
    $current = Get-CurrentTheme

    if ($current -eq $want.Theme) {
        return  # ja esta certo: nao escreve no registro nem loga
    }

    $alsoSystem = ($config.includeTaskbar -ne $false)
    Set-WindowsTheme -Theme $want.Theme -AlsoSystem $alsoSystem
    Write-Log ("tema: {0} -> {1}  (nascer {2}, por {3})" -f
        $current, $want.Theme,
        $want.Sun.Sunrise.ToString('HH:mm'),
        $want.Sun.Sunset.ToString('HH:mm'))
}

function Invoke-Status {
    $config = Get-Config
    $now = Get-Date
    $want = Get-DesiredTheme -Config $config -Now $now

    $next = if ($want.Theme -eq 'claro') { $want.Set } else {
        if ($now -lt $want.Rise) { $want.Rise }
        else { (Get-DesiredTheme -Config $config -Now $now.AddDays(1)).Rise }
    }

    Write-Host ''
    Write-Host "  local ............ $($config.city)  ($($config.lat), $($config.lon))"
    Write-Host "  agora ............ $($now.ToString('dd/MM/yyyy HH:mm'))"
    Write-Host "  nascer do sol .... $($want.Sun.Sunrise.ToString('HH:mm'))"
    Write-Host "  por do sol ....... $($want.Sun.Sunset.ToString('HH:mm'))"
    Write-Host "  tema esperado .... $($want.Theme)"
    Write-Host "  tema atual ....... $(Get-CurrentTheme)"
    Write-Host "  proxima virada ... $($next.ToString('dd/MM HH:mm'))"

    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) {
        $info = Get-ScheduledTaskInfo -TaskName $TaskName
        # o agendador usa 30/11/1999 como sentinela de "nunca executou"
        $last = if ($info.LastRunTime -and $info.LastRunTime.Year -gt 2000) {
            $info.LastRunTime.ToString('dd/MM HH:mm')
        } else { 'ainda nao rodou' }
        Write-Host "  tarefa ........... instalada ($($task.State)), ultima execucao $last"
    } else {
        Write-Host "  tarefa ........... NAO instalada  (rode: .\auto-theme.ps1 -Install)"
    }
    Write-Host ''
}

# -------------------------------------------------------------- instalar ----

function Invoke-Install {
    Get-Config | Out-Null  # valida antes de instalar

    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    }

    # chama o .vbs, nao o powershell.exe direto: sem admin a tarefa roda como
    # Interactive, e ai o console piscaria a cada execucao. Ver run-hidden.vbs.
    $launcher = Join-Path $ScriptDir 'run-hidden.vbs'
    if (-not (Test-Path $launcher)) { throw "run-hidden.vbs nao encontrado em $ScriptDir" }

    $action = New-ScheduledTaskAction `
        -Execute 'wscript.exe' `
        -Argument ('"{0}"' -f $launcher)

    # Dois gatilhos:
    #  1. Once com repeticao, comecando a meia-noite de hoje. Precisa ser um
    #     gatilho proprio: repeticao pendurada no AtLogOn so passa a contar
    #     depois que o logon dispara, ou seja, nao rodaria na sessao atual.
    #  2. AtLogOn, para acertar o tema assim que a maquina liga.
    # Repeticao e mais robusta a suspender/hibernar do que reagendar a proxima
    # virada a cada execucao: e idempotente e se autocorrige ao voltar do sleep.
    $repeating = New-ScheduledTaskTrigger -Once -At (Get-Date).Date `
        -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes) `
        -RepetitionDuration (New-TimeSpan -Days 3650)
    $atLogon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $trigger = @($repeating, $atLogon)

    # Interactive: e o unico LogonType que um usuario comum consegue registrar.
    # S4U exigiria o direito "logon como tarefa em lote", que so admin concede.
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

    $settings = New-ScheduledTaskSettingsSet `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries `
        -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 5) `
        -MultipleInstances IgnoreNew

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings `
        -Description 'Alterna o tema claro/escuro do Windows conforme o nascer e o por do sol.' | Out-Null

    Write-Host "Tarefa '$TaskName' registrada (a cada $IntervalMinutes min + no logon)."
    Invoke-Apply
    Write-Host "Tema aplicado para o horario atual."
}

function Invoke-Uninstall {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "Tarefa '$TaskName' removida. O tema atual foi mantido."
    } else {
        Write-Host "Tarefa '$TaskName' nao estava instalada."
    }
}

# ------------------------------------------------------------------ main ----

if ($Install) { Invoke-Install }
elseif ($Uninstall) { Invoke-Uninstall }
elseif ($Status) { Invoke-Status }
else { Invoke-Apply }
