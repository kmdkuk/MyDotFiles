# Install HackGen Console NF for the current user.
# winget, scoop and choco don't have it, so it comes from the official release.
# Installed files are kept as is: remove them first to upgrade.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Version = "2.10.0"
# Same digest as the Homebrew cask font-hackgen-nerd
$Sha256 = "f8abd483d5edfad88a78ed511978f43c83b43c48e364aa29ebe4a68217474428"
$Fonts = @("HackGenConsoleNF-Regular", "HackGenConsoleNF-Bold")

$FontDir = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
$RegPath = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts"

$Missing = @($Fonts | Where-Object { !(Test-Path "$FontDir\$_.ttf") })
if ($Missing.Count -gt 0) {
    $Work = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory $Work | Out-Null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $Zip = "$Work\HackGen.zip"
        Invoke-WebRequest -UseBasicParsing -OutFile $Zip `
            -Uri "https://github.com/yuru7/HackGen/releases/download/v$Version/HackGen_NF_v$Version.zip"
        if ((Get-FileHash $Zip -Algorithm SHA256).Hash -ne $Sha256) {
            throw "Checksum mismatch: HackGen_NF_v$Version.zip"
        }
        Expand-Archive $Zip -DestinationPath $Work
        New-Item -ItemType Directory -Force $FontDir | Out-Null
        foreach ($Name in $Missing) {
            Copy-Item "$Work\HackGen_NF_v$Version\$Name.ttf" $FontDir
        }
    }
    finally {
        Remove-Item -Recurse -Force $Work
    }
}

# Register the fonts, and load them so that no sign-out is needed
Add-Type -Namespace DotFiles -Name Font -MemberDefinition @'
[DllImport("gdi32.dll", CharSet = CharSet.Unicode)]
public static extern int AddFontResourceW(string path);
[DllImport("user32.dll")]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, uint flags, uint timeout, out IntPtr result);
'@

if (!(Test-Path $RegPath)) {
    New-Item -Force $RegPath | Out-Null
}
foreach ($Name in $Fonts) {
    $Path = "$FontDir\$Name.ttf"
    New-ItemProperty -Path $RegPath -Name "$Name (TrueType)" -Value $Path -PropertyType String -Force | Out-Null
    if ([DotFiles.Font]::AddFontResourceW($Path) -eq 0) {
        Write-Warning "Failed to load $Path"
    }
}
# HWND_BROADCAST, WM_FONTCHANGE, SMTO_ABORTIFHUNG
$Result = [IntPtr]::Zero
[void][DotFiles.Font]::SendMessageTimeout([IntPtr]0xffff, 0x1D, [IntPtr]::Zero, [IntPtr]::Zero, 2, 5000, [ref]$Result)
Write-Output "HackGen Console NF is installed."
