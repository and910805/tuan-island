param(
    [string]$CurrentVersion,
    [string]$PublicKey,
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
    [uri]$Address, [IO.Stream]$Destination, [long]$Limit, [string[]]$Hosts, [int]$Seconds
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
                }
                return
            } finally { $stream.Dispose() }
        } finally { $response.Dispose() }
    }
    throw 'Too many update redirects.'
}

function Receive-VerifiedInstaller($Installer) {
    $cache = Join-Path $env:LOCALAPPDATA ('TuanIsland\setup-updates\' + $Installer.sha256.ToLowerInvariant())
    $null = [IO.Directory]::CreateDirectory($cache)
    $target = Join-Path $cache 'TuanIslandSetup.exe'
    if (Test-InstallerFile $target $Installer) { return $target }
    $temporary = Join-Path $cache ([guid]::NewGuid().ToString('N') + '.part')
    try {
        $file = [IO.File]::Open($temporary, 'CreateNew', 'Write', 'None')
        try {
            Copy-TrustedHttps $Installer.url $file $Installer.bytes @(
                'github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com'
            ) 180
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

if ($MyInvocation.InvocationName -eq '.') { return }

try {
    $current = Convert-ReleaseVersion $CurrentVersion
    if ($null -eq $current) { exit 0 }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $body = [IO.MemoryStream]::new()
    try {
        Copy-TrustedHttps $Feed $body 16384 @('raw.githubusercontent.com') 8
        $update = Get-VerifiedUpdate ($body.ToArray()) $PublicKey $current
    } finally { $body.Dispose() }
} catch {
    if ($CheckOnly) { Write-Error -ErrorAction Continue $_; exit 1 }
    # Offline or unverifiable feed: the embedded installer is still available.
    exit 0
}

if ($CheckOnly) {
    if ($null -eq $update) { Write-Output '{"newer":false}' }
    else { $update | ConvertTo-Json -Compress }
    exit 0
}
if ($null -eq $update) { exit 0 }

try {
    Add-Type -AssemblyName System.Windows.Forms
    $action = if ($null -eq $update.Installer) { '開啟 GitHub 下載頁' } else { '下載並開啟新版安裝程式' }
    $choice = [Windows.Forms.MessageBox]::Show(
        "GitHub 已有新版 $($update.Version)。`r`n`r`n選「是」則$action。選「否」可繼續使用手上的安裝檔。",
        '糰糰島安裝程式', 'YesNo', 'Information'
    )
    if ($choice -ne 'Yes') { exit 0 }
    if ($null -eq $update.Installer) {
        Start-Process $update.Page
    } else {
        $target = Receive-VerifiedInstaller $update.Installer
        if (-not (Test-InstallerFile $target $update.Installer)) { throw 'Installer checksum mismatch.' }
        Start-Process -FilePath $target
    }
    exit 42
} catch {
    [void][Windows.Forms.MessageBox]::Show(
        '無法開啟已驗證的新版。可稍後重試，或繼續使用手上的安裝檔。',
        '糰糰島安裝程式', 'OK', 'Warning'
    )
    exit 0
}
