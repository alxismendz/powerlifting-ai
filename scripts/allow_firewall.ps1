# Abre en el Firewall de Windows los puertos del servidor SOLO para redes privadas.
# Ejecutar en PowerShell COMO ADMINISTRADOR:
#   powershell -ExecutionPolicy Bypass -File scripts\allow_firewall.ps1
param([int]$HttpPort = 8000, [int]$DiscoveryPort = 37020)

New-NetFirewallRule -DisplayName "Powerlifting AI - API ($HttpPort/TCP)" `
  -Direction Inbound -Protocol TCP -LocalPort $HttpPort -Action Allow -Profile Private | Out-Null
New-NetFirewallRule -DisplayName "Powerlifting AI - Descubrimiento ($DiscoveryPort/UDP)" `
  -Direction Inbound -Protocol UDP -LocalPort $DiscoveryPort -Action Allow -Profile Private | Out-Null
Write-Host "Reglas creadas. Verifique que su Wi-Fi este marcada como red PRIVADA:"
Write-Host "  Configuracion > Red e Internet > Wi-Fi > (su red) > Tipo de perfil de red > Privada"
Get-NetConnectionProfile | Format-Table Name, InterfaceAlias, NetworkCategory
