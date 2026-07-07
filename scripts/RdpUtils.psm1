<#
.SYNOPSIS
    Shared helper functions for the RDP-over-Tailscale GitHub Actions workflow.

.DESCRIPTION
    This module centralizes logic that was previously duplicated across several
    inline "run" blocks in .github/workflows/main.yml (Terminal Server registry
    writes, secure password generation, locating the Tailscale executable and the
    error-and-exit idiom).
#>

$TerminalServerRoot = 'HKLM:\System\CurrentControlSet\Control\Terminal Server'
$RdpTcpStation      = "$TerminalServerRoot\WinStations\RDP-Tcp"

function Stop-WithError {
    <#
    .SYNOPSIS
        Writes an error message and terminates the current step with a non-zero
        exit code. Replaces the repeated "Write-Error ...; exit 1" idiom.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Message,

        [int] $ExitCode = 1
    )

    Write-Error $Message
    exit $ExitCode
}

function Set-TerminalServerProperty {
    <#
    .SYNOPSIS
        Sets a single Terminal Server registry value. Wraps the repeated
        Set-ItemProperty calls against the Terminal Server keys.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        $Value
    )

    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Force
}

function Enable-SecureRemoteDesktop {
    <#
    .SYNOPSIS
        Enables Remote Desktop and configures the RDP-Tcp security settings by
        writing the required Terminal Server registry values.
    #>
    [CmdletBinding()]
    param()

    Set-TerminalServerProperty -Path $TerminalServerRoot -Name 'fDenyTSConnections' -Value 0
    Set-TerminalServerProperty -Path $RdpTcpStation -Name 'UserAuthentication' -Value 0
    Set-TerminalServerProperty -Path $RdpTcpStation -Name 'SecurityLayer' -Value 0
}

function New-SecureRandomPassword {
    <#
    .SYNOPSIS
        Generates a random password containing upper/lower case letters, digits
        and special characters, then shuffles the result.
    #>
    [CmdletBinding()]
    param(
        [int] $CountPerClass = 4
    )

    $charSet = @{
        Upper   = [char[]](65..90)                                   # A-Z
        Lower   = [char[]](97..122)                                  # a-z
        Number  = [char[]](48..57)                                   # 0-9
        Special = ([char[]](33..47) + [char[]](58..64) +
                   [char[]](91..96) + [char[]](123..126))            # Special characters
    }

    $rawPassword = @()
    foreach ($class in 'Upper', 'Lower', 'Number', 'Special') {
        $rawPassword += $charSet[$class] | Get-Random -Count $CountPerClass
    }

    return -join ($rawPassword | Sort-Object { Get-Random })
}

function Get-TailscaleExe {
    <#
    .SYNOPSIS
        Returns the full path to the Tailscale executable.
    #>
    [CmdletBinding()]
    param()

    return "$env:ProgramFiles\Tailscale\tailscale.exe"
}

function Wait-TailscaleIp {
    <#
    .SYNOPSIS
        Waits for Tailscale to assign an IPv4 address, retrying until one is
        available or the retry budget is exhausted.
    #>
    [CmdletBinding()]
    param(
        [int] $Retries = 10,
        [int] $DelaySeconds = 5
    )

    $tailscale = Get-TailscaleExe
    $tsIP = $null
    $attempt = 0

    while (-not $tsIP -and $attempt -lt $Retries) {
        $tsIP = & $tailscale ip -4
        Start-Sleep -Seconds $DelaySeconds
        $attempt++
    }

    return $tsIP
}

Export-ModuleMember -Function `
    Stop-WithError, `
    Set-TerminalServerProperty, `
    Enable-SecureRemoteDesktop, `
    New-SecureRandomPassword, `
    Get-TailscaleExe, `
    Wait-TailscaleIp
