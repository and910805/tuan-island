param(
    [string]$CurrentVersion,
    [string]$PublicKey,
    [ValidatePattern('^[A-Za-z0-9._-]+$')][string]$ProductId,
    [switch]$SkipOnline,
    [switch]$CheckOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Repo = 'https://github.com/and910805/tuan-island'
$Feed = 'https://raw.githubusercontent.com/and910805/tuan-island/update-feed/windows-manifest.json'
$MaximumInstallerBytes = 512MB

function Convert-ReleaseVersion([string]$Value) {
    if ($Value -match '^([0-9]{1,6})\.([0-9]{1,6})-dev r([1-9][0-9]{0,5})(?: QA| local QA)?$') {
        $Value = '{0}.{1}.{2}-dev' -f $Matches[1], $Matches[2], $Matches[3]
    }
    if ($Value -notmatch '^([0-9]{1,6})\.([0-9]{1,6})\.([1-9][0-9]{0,5})-dev$') {
        return $null
    }
    return [version]('{0}.{1}.{2}' -f $Matches[1], $Matches[2], $Matches[3])
}

function Get-InstalledReleaseVersion([string]$Id) {
    if ([string]::IsNullOrEmpty($Id)) { return $null }
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\' + $Id
    $record = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
    if ($null -eq $record -or -not $record.PSObject.Properties['InstallLocation'] -or
        -not $record.PSObject.Properties['DisplayVersion'] -or -not $record.InstallLocation) { return $null }
    $game = Join-Path -Path $record.InstallLocation -ChildPath 'TuanIsland.exe'
    if (-not (Test-Path -LiteralPath $game -PathType Leaf)) { return $null }
    return Convert-ReleaseVersion ([string]$record.DisplayVersion)
}

function Read-DerValue([IO.BinaryReader]$Reader, [byte]$Tag) {
    if ($Reader.ReadByte() -ne $Tag) { throw 'Unexpected public key format.' }
    $length = [int]$Reader.ReadByte()
    if ($length -ge 128) {
        $octets = $length -band 127
        if ($octets -lt 1 -or $octets -gt 2) { throw 'Invalid public key length.' }
        $length = 0
        for ($i = 0; $i -lt $octets; $i++) { $length = $length * 256 + $Reader.ReadByte() }
    }
    $value = $Reader.ReadBytes($length)
    if ($value.Length -ne $length) { throw 'Truncated public key.' }
    return ,$value
}

function New-DerReader([byte[]]$Bytes) {
    return [IO.BinaryReader]::new([IO.MemoryStream]::new($Bytes))
}

function Read-UpdateKey([string]$Path) {
    $base64 = [IO.File]::ReadAllText($Path) -replace '-----BEGIN PUBLIC KEY-----|-----END PUBLIC KEY-----|\s', ''
    $root = New-DerReader ([Convert]::FromBase64String($base64))
    $wrapper = New-DerReader (Read-DerValue $root 48)
    try {
        $null = Read-DerValue $wrapper 48
        [byte[]]$bits = Read-DerValue $wrapper 3
        if ($bits.Length -lt 2 -or $bits[0] -ne 0) { throw 'Invalid public key bits.' }
        $key = New-DerReader $bits[1..($bits.Length - 1)]
        $rsa = New-DerReader (Read-DerValue $key 48)
        try {
            [byte[]]$modulus = Read-DerValue $rsa 2
            if ($modulus[0] -eq 0) { $modulus = $modulus[1..($modulus.Length - 1)] }
            if ($modulus.Length -lt 256) { throw 'Invalid public key size.' }
            $parameters = [Security.Cryptography.RSAParameters]::new()
            $parameters.Modulus = $modulus
            $parameters.Exponent = Read-DerValue $rsa 2
            return $parameters
        } finally {
            $rsa.Dispose()
            $key.Dispose()
        }
    } finally {
        $wrapper.Dispose()
        $root.Dispose()
    }
}

function Get-VerifiedUpdate([byte[]]$Body, [string]$KeyPath, [version]$Installed) {
    $envelope = [Text.Encoding]::UTF8.GetString($Body) | ConvertFrom-Json
    if ($envelope.algorithm -cne 'rsa-sha256') { throw 'Invalid update signature algorithm.' }
    $payload = [Convert]::FromBase64String($envelope.payload)
    $signature = [Convert]::FromBase64String($envelope.signature)
    $provider = [Security.Cryptography.CspParameters]::new(24)
    $rsa = [Security.Cryptography.RSACryptoServiceProvider]::new($provider)
    try {
        $rsa.PersistKeyInCsp = $false
        $rsa.ImportParameters((Read-UpdateKey $KeyPath))
        if (-not $rsa.VerifyData($payload, 'SHA256', $signature)) { throw 'Invalid update signature.' }
    } finally { $rsa.Dispose() }
    $manifest = [Text.Encoding]::UTF8.GetString($payload) | ConvertFrom-Json
    $latest = Convert-ReleaseVersion $manifest.latest_version
    $minimum = Convert-ReleaseVersion $manifest.minimum_version
    if ($null -eq $latest -or $null -eq $minimum -or $latest -lt $minimum) { throw 'Invalid release version.' }
    if ($latest -le $Installed) { return $null }
    $tag = 'v{0}.{1}-dev-r{2}' -f $latest.Major, $latest.Minor, $latest.Build
    $page = "$Repo/releases/tag/$tag"
    if ($manifest.download_url -cne $page) { throw 'Invalid release page.' }
    $installer = $null
    if ($null -ne $manifest.PSObject.Properties['windows_installer']) {
        $installer = $manifest.windows_installer
        $name = 'TuanIslandSetup-{0}.{1}-dev-r{2}.exe' -f $latest.Major, $latest.Minor, $latest.Build
        if ($installer.url -cne "$Repo/releases/download/$tag/$name" -or
            ($installer.bytes -isnot [int] -and $installer.bytes -isnot [long]) -or
            $installer.bytes -lt 1 -or $installer.bytes -gt $MaximumInstallerBytes -or
            $installer.sha256 -notmatch '\A[0-9a-fA-F]{64}\z') {
            throw 'Invalid installer descriptor.'
        }
    }
    return [pscustomobject]@{ Version = $manifest.latest_version; Page = $page; Installer = $installer }
}

function Copy-TrustedHttps(
    [uri]$Address, [IO.Stream]$Destination, [long]$Limit, [string[]]$Hosts, [int]$Seconds,
    [scriptblock]$Progress = $null
) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    for ($redirect = 0; $redirect -le 4; $redirect++) {
        if ($Address.Scheme -cne 'https' -or $Address.Host -notin $Hosts -or
            $Address.UserInfo -or $Address.Fragment -or -not $Address.IsDefaultPort) {
            throw 'Update address is outside GitHub.'
        }
        $request = [Net.HttpWebRequest][Net.WebRequest]::Create($Address)
        $request.AllowAutoRedirect = $false
        $request.Timeout = 6000
        $request.ReadWriteTimeout = 8000
        $request.UserAgent = 'TuanIsland-Setup'
        $request.CachePolicy = [Net.Cache.RequestCachePolicy]::new([Net.Cache.RequestCacheLevel]::NoCacheNoStore)
        $response = $request.GetResponse()
        try {
            $status = [int]$response.StatusCode
            if ($status -in @(301, 302, 303, 307, 308)) {
                $location = $response.Headers['Location']
                if (-not $location) { throw 'Missing update redirect.' }
                $Address = [uri]::new($Address, $location)
                continue
            }
            if ($status -ne 200 -or $response.ContentLength -gt $Limit) { throw 'Invalid download response.' }
            $stream = $response.GetResponseStream()
            try {
                $buffer = [byte[]]::new(65536)
                while (($count = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                    if ($timer.Elapsed.TotalSeconds -gt $Seconds -or $Destination.Position + $count -gt $Limit) {
                        throw 'Update download exceeded its limits.'
                    }
                    $Destination.Write($buffer, 0, $count)
                    # The callback may throw OperationCanceledException; finally blocks clean up.
                    if ($Progress) { $null = & $Progress ([long]$Destination.Position) $Limit $false }
                }
                if ($Progress -and $Destination.Position -eq $Limit) {
                    $null = & $Progress ([long]$Destination.Position) $Limit $true
                }
                return
            } finally { $stream.Dispose() }
        } finally { $response.Dispose() }
    }
    throw 'Too many update redirects.'
}

function Receive-VerifiedInstaller($Installer, [scriptblock]$Progress = $null) {
    $cache = Join-Path $env:LOCALAPPDATA ('TuanIsland\setup-updates\' + $Installer.sha256.ToLowerInvariant())
    $null = [IO.Directory]::CreateDirectory($cache)
    $target = Join-Path $cache 'TuanIslandSetup.exe'
    if (Test-InstallerFile $target $Installer) { return $target }
    $temporary = Join-Path $cache ([guid]::NewGuid().ToString('N') + '.part')
    try {
        $file = [IO.File]::Open($temporary, 'CreateNew', 'Write', 'None')
        try {
            if ($Progress) { $null = & $Progress ([long]0) $Installer.bytes $false }
            Copy-TrustedHttps $Installer.url $file $Installer.bytes @(
                'github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com'
            ) 180 $Progress
        } finally { $file.Dispose() }
        if (-not (Test-InstallerFile $temporary $Installer)) { throw 'Installer checksum mismatch.' }
        if (-not (Test-InstallerFile $target $Installer)) {
            Move-Item -LiteralPath $temporary -Destination $target -Force
        }
        return $target
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
}

function Test-InstallerFile([string]$Path, $Installer) {
    if (-not [IO.File]::Exists($Path) -or ([IO.FileInfo]::new($Path)).Length -ne $Installer.bytes) {
        return $false
    }
    $source = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $digest = [BitConverter]::ToString($sha.ComputeHash($source)).Replace('-', '')
        return $digest -ieq $Installer.sha256
    } finally {
        $source.Dispose()
        $sha.Dispose()
    }
}

# Returns only the verified installer path. Throws OperationCanceledException if the
# user cancels. The dialog is created lazily, so a cache hit never shows one.
function Receive-InstallerWithProgress($Installer) {
    Add-Type -AssemblyName System.Windows.Forms
    $state = @{ Form = $null; Label = $null; Bar = $null; Cancel = $null; Cancelled = $false
                Clock = [Diagnostics.Stopwatch]::StartNew(); Last = -1000 }
    $callback = {
        param([long]$Received, [long]$Total, [bool]$Final)
        if ($null -eq $state.Form) {
            $form = [Windows.Forms.Form]::new()
            $form.Text = '糰糰島安裝程式'
            $form.ClientSize = [Drawing.Size]::new(380, 120)
            $form.FormBorderStyle = 'FixedDialog'
            $form.ControlBox = $false
            $form.MaximizeBox = $false
            $form.MinimizeBox = $false
            $form.StartPosition = 'CenterScreen'
            $form.TopMost = $true
            $label = [Windows.Forms.Label]::new()
            $label.AutoSize = $false
            $label.SetBounds(16, 14, 348, 22)
            $label.Text = '正在連線至 GitHub…'
            $bar = [Windows.Forms.ProgressBar]::new()
            $bar.SetBounds(16, 42, 348, 22)
            $bar.Minimum = 0
            $bar.Maximum = 100
            $cancel = [Windows.Forms.Button]::new()
            $cancel.Text = '取消'
            $cancel.SetBounds(284, 80, 80, 28)
            $cancel.Tag = $state
            $cancel.Add_Click({
                param($sender, $eventArgs)
                $sender.Tag['Cancelled'] = $true
                $sender.Enabled = $false
            })
            $form.CancelButton = $cancel
            $form.Controls.AddRange(@($label, $bar, $cancel))
            $state.Form = $form
            $state.Label = $label
            $state.Bar = $bar
            $state.Cancel = $cancel
            $form.Show()
            [Windows.Forms.Application]::DoEvents()
        }
        $now = $state.Clock.ElapsedMilliseconds
        if ($Final -or ($now - $state.Last) -ge 100) {
            $state.Last = $now
            if ($Total -gt 0 -and $Received -gt 0) {
                $percent = [int][Math]::Min(100, [Math]::Floor($Received * 100 / $Total))
                $state.Bar.Value = $percent
                $state.Label.Text = "正在下載新版安裝程式… $percent%"
            }
            [Windows.Forms.Application]::DoEvents()
        }
        if ($state.Cancelled) { throw [OperationCanceledException]::new('Update download cancelled.') }
        if ($Final) {
            $state.Label.Text = '下載完成，正在驗證…'
            $state.Cancel.Enabled = $false
            $state.Form.Refresh()
        }
    }.GetNewClosure()
    try {
        return (Receive-VerifiedInstaller $Installer $callback)
    } finally {
        if ($null -ne $state.Form) { $state.Form.Close(); $state.Form.Dispose() }
    }
}

function Open-SetupUpdate($Installer, [scriptblock]$Retry) {
    do {
        try {
            $target = Receive-InstallerWithProgress $Installer
            if (-not (Test-InstallerFile $target $Installer)) { throw 'Installer checksum mismatch.' }
            Start-Process -FilePath $target
            return $true
        } catch [OperationCanceledException] {
            return $false
        } catch {
            # Receive-VerifiedInstaller disposes the stream and removes the partial file before retry.
        }
    } while (& $Retry)
    return $false
}

if ($MyInvocation.InvocationName -eq '.') { return }

$current = Convert-ReleaseVersion $CurrentVersion
if ($null -eq $current) { exit 1 }
$installed = Get-InstalledReleaseVersion $ProductId
$allowBundled = $null -eq $installed -or $installed -le $current
$fallbackExit = if ($allowBundled) { 0 } else { 43 }
if ($SkipOnline) { exit $fallbackExit }
$comparison = if ($allowBundled) { $current } else { $installed }
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $body = [IO.MemoryStream]::new()
    try {
        Copy-TrustedHttps $Feed $body 16384 @('raw.githubusercontent.com') 8
        $update = Get-VerifiedUpdate ($body.ToArray()) $PublicKey $comparison
    } finally { $body.Dispose() }
} catch {
    if ($CheckOnly) { Write-Error -ErrorAction Continue $_; exit 1 }
    # Offline or unverifiable feed: only an equal or newer bundled build may install.
    exit $fallbackExit
}

if ($CheckOnly) {
    if ($null -eq $update) { Write-Output '{"newer":false}' }
    else { $update | ConvertTo-Json -Compress }
    exit 0
}
if ($null -eq $update) { exit $fallbackExit }

$decline = if ($allowBundled) { '繼續使用手上的安裝檔' } else { '保留電腦上已安裝的版本' }
try {
    Add-Type -AssemblyName System.Windows.Forms
    $action = if ($null -eq $update.Installer) { '開啟 GitHub 下載頁' } else { '下載並開啟新版安裝程式' }
    $choice = [Windows.Forms.MessageBox]::Show(
        "GitHub 已有新版 $($update.Version)。`r`n`r`n選「是」則$action。選「否」可$decline。",
        '糰糰島安裝程式', 'YesNo', 'Information'
    )
    if ($choice -ne 'Yes') { exit $fallbackExit }
    if ($null -eq $update.Installer) {
        Start-Process $update.Page
        exit 42
    }
    $opened = Open-SetupUpdate $update.Installer {
        [Windows.Forms.MessageBox]::Show(
            "下載、驗證或開啟新版時發生問題。`r`n`r`n可以重試，或取消並$decline。",
            '糰糰島安裝程式', 'RetryCancel', 'Warning'
        ) -eq 'Retry'
    }
    if ($opened) { exit 42 }
    exit $fallbackExit
} catch {
    [void][Windows.Forms.MessageBox]::Show(
        "無法開啟已驗證的新版。可稍後重試，也可$decline。",
        '糰糰島安裝程式', 'OK', 'Warning'
    )
    exit $fallbackExit
}
