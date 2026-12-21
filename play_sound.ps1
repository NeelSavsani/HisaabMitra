
param(
    [Parameter(Mandatory = $true)]
    [string]$FilePath
)

# Load Windows MCI audio API
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public class MCIAudio
{
    [DllImport("winmm.dll", CharSet = CharSet.Auto)]
    public static extern int mciSendString(
        string command,
        StringBuilder buffer,
        int bufferSize,
        IntPtr callback
    );
}
'@

# Validate MP3 file
if (!(Test-Path -LiteralPath $FilePath)) {
    Write-Host "ERROR: Sound file not found: $FilePath"
    exit 1
}

$FilePath = [System.IO.Path]::GetFullPath($FilePath)

# Open and play MP3
$openCommand = 'open "' + $FilePath + '" type mpegvideo alias mySound'

$result = [MCIAudio]::mciSendString(
    $openCommand, $null, 0, [IntPtr]::Zero
)

if ($result -ne 0) {
    Write-Host "ERROR: Unable to open MP3. Code: $result"
    exit 1
}

try {
    $result = [MCIAudio]::mciSendString(
        "play mySound wait",
        $null, 0, [IntPtr]::Zero
    )

    if ($result -ne 0) {
        Write-Host "ERROR: Unable to play MP3. Code: $result"
        exit 1
    }
}
finally {
    [void][MCIAudio]::mciSendString(
        "close mySound", $null, 0, [IntPtr]::Zero
    )
}

exit 0
