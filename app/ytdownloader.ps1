# YT Downloader - Interactive PowerShell TUI
# Compatible with Windows PowerShell 5.1+ and PowerShell 7+

[CmdletBinding()]
param(
    [string]$Url = ""
)

$ErrorActionPreference = "Stop"

try {
    [Console]::InputEncoding = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch {}

$AppVersion = "1.0.0"
$AppDir = $PSScriptRoot
$BinDir = Join-Path $AppDir "bin"
$ConfigPath = Join-Path $AppDir "config.json"

function Get-DefaultDownloadDir {
    try {
        $shell = New-Object -ComObject Shell.Application
        $downloads = $shell.NameSpace("shell:Downloads").Self.Path
        if ($downloads -and (Test-Path $downloads)) {
            return (Join-Path $downloads "YTDownloader")
        }
    } catch {}
    $userProfile = [Environment]::GetFolderPath("UserProfile")
    return (Join-Path $userProfile "Downloads\YTDownloader")
}

function Load-AppConfig {
    $defaultDir = Get-DefaultDownloadDir
    $cfg = [PSCustomObject]@{
        OutputDir = $defaultDir
    }
    if (Test-Path $ConfigPath) {
        try {
            $raw = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($raw.OutputDir -and $raw.OutputDir.Trim() -ne "") {
                $cfg.OutputDir = $raw.OutputDir.Trim()
            }
        } catch {}
    }
    return $cfg
}

function Save-AppConfig {
    param([PSCustomObject]$Config)
    try {
        $json = $Config | ConvertTo-Json -Depth 3
        [System.IO.File]::WriteAllText($ConfigPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch {}
}

function Resolve-ToolPath {
    param(
        [string]$ExeName,
        [string]$LocalBinDir
    )
    $localPath = Join-Path $LocalBinDir $ExeName
    if (Test-Path $localPath) {
        return $localPath
    }
    $cmd = Get-Command $ExeName -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    return $null
}

function Format-Bytes {
    param([double]$Bytes)
    if ($Bytes -le 0) { return "~?" }
    if ($Bytes -ge 1GB) { return ("~{0:N2} GB" -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ("~{0:N1} MB" -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ("~{0:N0} KB" -f ($Bytes / 1KB)) }
    return ("~{0:N0} B" -f $Bytes)
}

function Get-CodecLabel {
    param([string]$Codec)
    if (-not $Codec -or $Codec -eq "none") { return "-" }
    if ($Codec -match "^avc1") { return "H.264" }
    if ($Codec -match "^av01") { return "AV1" }
    if ($Codec -match "^vp0?9") { return "VP9" }
    if ($Codec -match "^vp8") { return "VP8" }
    if ($Codec -match "^mp4a") { return "AAC" }
    if ($Codec -match "^opus") { return "Opus" }
    if ($Codec -match "^mp3") { return "MP3" }
    return $Codec
}

function Get-EstimatedFormatSize {
    param(
        [object]$Format,
        [double]$DurationSec
    )
    if (-not $Format) { return 0 }
    if ($Format.filesize -and [double]$Format.filesize -gt 0) {
        return [double]$Format.filesize
    }
    if ($Format.filesize_approx -and [double]$Format.filesize_approx -gt 0) {
        return [double]$Format.filesize_approx
    }
    $rate = 0.0
    if ($Format.tbr -and [double]$Format.tbr -gt 0) {
        $rate = [double]$Format.tbr
    } elseif ($Format.abr -and [double]$Format.abr -gt 0) {
        $rate = [double]$Format.abr
    }
    if ($rate -gt 0 -and $DurationSec -gt 0) {
        return ($rate * 1000.0 / 8.0) * $DurationSec
    }
    return 0
}

function Get-ResolutionTierLabel {
    param([int]$Res)
    if ($Res -ge 2160) { return "4K (2160p Ultra HD)" }
    if ($Res -ge 1440) { return "2K (1440p QHD)" }
    if ($Res -ge 1080) { return "1080p (Full HD)" }
    if ($Res -ge 720) { return "720p (HD)" }
    if ($Res -ge 480) { return "480p (SD)" }
    if ($Res -ge 360) { return "360p (Standar)" }
    if ($Res -ge 240) { return "240p (Hemat)" }
    if ($Res -ge 144) { return "144p (Minimum)" }
    return "${Res}p (Rendah)"
}

function Get-Mp3TierDefinitions {
    return @(
        @{ Label = "MP3 320 kbps"; Quality = "320K"; ApproxKbps = 320; Note = "CBR - Kualitas Maksimal" },
        @{ Label = "MP3 256 kbps"; Quality = "256K"; ApproxKbps = 256; Note = "CBR - Kualitas Tinggi" },
        @{ Label = "MP3 192 kbps"; Quality = "192K"; ApproxKbps = 192; Note = "CBR - Standar Jernih (Recommended)" },
        @{ Label = "MP3 128 kbps"; Quality = "128K"; ApproxKbps = 128; Note = "CBR - Ukuran Ringan" },
        @{ Label = "MP3 VBR V0";   Quality = "0";    ApproxKbps = 245; Note = "VBR ~245 kbps - Optimal" }
    )
}

function Truncate-Text {
    param(
        [string]$Text,
        [int]$MaxLen = 40
    )
    if (-not $Text) { return "" }
    if ($Text.Length -le $MaxLen) { return $Text }
    return ($Text.Substring(0, [Math]::Max(1, $MaxLen - 3)) + "...")
}

function Extract-UrlsFromText {
    param(
        [string]$Text,
        [switch]$YouTubeOnly
    )
    $list = New-Object System.Collections.Generic.List[string]
    if (-not $Text) { return @() }
    $matches = [regex]::Matches($Text, "https?://[^\s,;""'<>]+")
    foreach ($m in $matches) {
        $u = $m.Value.Trim().TrimEnd([char[]]@('.', ')', ']', '}'))
        if ($YouTubeOnly) {
            if ($u -notmatch "^https?://(www\.|m\.|music\.)?(youtube\.com|youtu\.be)/") {
                continue
            }
        }
        if (-not $list.Contains($u)) {
            $list.Add($u)
        }
    }
    return $list.ToArray()
}

function Show-Header {
    param(
        [string]$OutputDir,
        [hashtable]$Tools
    )
    Clear-Host
    try {
        $Host.UI.RawUI.WindowTitle = "YT Downloader v$AppVersion"
    } catch {}

    Write-Host "+======================================================================+" -ForegroundColor Red
    Write-Host "|                         YT DOWNLOADER v$AppVersion                         |" -ForegroundColor White
    Write-Host "|              YouTube MP4 (hingga 4K) & MP3 Downloader                |" -ForegroundColor Gray
    Write-Host "+======================================================================+" -ForegroundColor Red

    $ytStatus = if ($Tools.YtDlp) { "OK" } else { "HILANG" }
    $ffStatus = if ($Tools.Ffmpeg) { "OK" } else { "HILANG" }
    $jsStatus = if ($Tools.Deno) { "Deno OK" } elseif ($Tools.Node) { "Node OK" } else { "Tidak ada (opsional)" }

    Write-Host ("  Folder Simpan : ") -NoNewline -ForegroundColor DarkGray
    Write-Host $OutputDir -ForegroundColor Cyan
    Write-Host ("  Komponen      : yt-dlp [{0}]  ffmpeg [{1}]  JS Runtime [{2}]" -f $ytStatus, $ffStatus, $jsStatus) -ForegroundColor DarkGray
    Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray
}

function Select-OutputFolder {
    param([string]$CurrentDir)
    Write-Host ""
    Write-Host "Pilih cara menentukan folder simpan:" -ForegroundColor Yellow
    Write-Host "  [1] Pilih lewat jendela Windows (Browse Folder)"
    Write-Host "  [2] Ketik path folder secara manual"
    Write-Host "  [0] Batal"
    $choice = (Read-Host "Pilihan").Trim()
    if ($choice -eq "1") {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $owner = New-Object System.Windows.Forms.Form
            $owner.TopMost = $true
            $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
            $dialog.Description = "Pilih folder tujuan penyimpanan hasil download"
            if (Test-Path $CurrentDir) {
                $dialog.SelectedPath = $CurrentDir
            }
            $dialog.ShowNewFolderButton = $true
            $result = $dialog.ShowDialog($owner)
            $owner.Dispose()
            if ($result -eq [System.Windows.Forms.DialogResult]::OK -and $dialog.SelectedPath) {
                return $dialog.SelectedPath
            }
        } catch {
            Write-Host "Gagal membuka dialog folder, silakan ketik path manual." -ForegroundColor Yellow
        }
    } elseif ($choice -eq "2") {
        $typed = (Read-Host "Masukkan path folder baru").Trim().Trim('"')
        if ($typed -ne "") {
            return $typed
        }
    }
    return $CurrentDir
}

function Get-ClipboardYouTubeUrls {
    try {
        $clip = (Get-Clipboard -Raw -ErrorAction SilentlyContinue)
        if ($clip) {
            return @(Extract-UrlsFromText -Text $clip -YouTubeOnly)
        }
    } catch {}
    return @()
}

function Invoke-ProcessCaptureUtf8 {
    param(
        [string]$FilePath,
        [string[]]$Arguments
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $escapedArgs = foreach ($a in $Arguments) {
        if ($a -match '[\s"]') {
            '"' + ($a -replace '(\\*)"', '$1$1\"') + '"'
        } else {
            $a
        }
    }
    $psi.Arguments = ($escapedArgs -join " ")
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $proc.WaitForExit()

    return [PSCustomObject]@{
        ExitCode = $proc.ExitCode
        StdOut   = $stdoutTask.GetAwaiter().GetResult()
        StdErr   = $stderrTask.GetAwaiter().GetResult()
    }
}

function Get-CommonYtDlpArgs {
    param([hashtable]$Tools)
    $args = @("--no-playlist")
    if ($Tools.Ffmpeg) {
        $args += @("--ffmpeg-location", (Split-Path $Tools.Ffmpeg -Parent))
    }
    if ($Tools.Deno) {
        $args += @("--js-runtimes", ("deno:" + $Tools.Deno))
    } elseif ($Tools.Node) {
        $args += @("--js-runtimes", ("node:" + $Tools.Node))
    }
    return $args
}

function Get-VideoAnalysis {
    param(
        [string]$VideoUrl,
        [hashtable]$Tools
    )
    $args = Get-CommonYtDlpArgs -Tools $Tools
    $args += @(
        "--quiet",
        "--no-warnings",
        "--print", "%(.{id,title,uploader,channel,duration_string,duration,is_live,live_status,webpage_url})j",
        "--print", "%(formats.:.{format_id,ext,vcodec,acodec,height,width,fps,abr,tbr,asr,filesize,filesize_approx,format_note,dynamic_range,protocol})j",
        $VideoUrl
    )

    $res = Invoke-ProcessCaptureUtf8 -FilePath $Tools.YtDlp -Arguments $args
    if ($res.ExitCode -ne 0) {
        return [PSCustomObject]@{
            Success = $false
            Error   = ($res.StdErr.Trim())
        }
    }

    $lines = @($res.StdOut -split "`r?`n" | Where-Object { $_.Trim() -ne "" })
    if ($lines.Count -lt 2) {
        return [PSCustomObject]@{
            Success = $false
            Error   = "Data format tidak ditemukan dari link tersebut."
        }
    }

    try {
        $meta = $lines[0] | ConvertFrom-Json
        $formatsRaw = $lines[1] | ConvertFrom-Json
        if ($formatsRaw -is [System.Array]) {
            $formats = $formatsRaw
        } elseif ($formatsRaw) {
            $formats = @($formatsRaw)
        } else {
            $formats = @()
        }
    } catch {
        return [PSCustomObject]@{
            Success = $false
            Error   = ("Gagal membaca metadata video: " + $_.Exception.Message)
        }
    }

    $durationSec = 0.0
    if ($meta.duration) {
        $durationSec = [double]$meta.duration
    }

    # Filter real video streams (exclude storyboards / mhtml)
    $videoStreams = @($formats | Where-Object {
        $_.vcodec -and $_.vcodec -ne "none" -and
        $_.height -and [int]$_.height -gt 0 -and
        $_.ext -ne "mhtml" -and $_.protocol -ne "mhtml"
    })

    # Filter audio-only streams
    $audioStreams = @($formats | Where-Object {
        $_.acodec -and $_.acodec -ne "none" -and
        (-not $_.vcodec -or $_.vcodec -eq "none") -and
        $_.ext -ne "mhtml" -and $_.protocol -ne "mhtml"
    })

    # Best audio stream overall and best M4A (AAC) stream for MP4 muxing
    $bestAudio = $audioStreams | Sort-Object @{Expression={[double]($_.abr)}; Descending=$true}, @{Expression={[double]($_.tbr)}; Descending=$true} | Select-Object -First 1
    $bestM4aAudio = $audioStreams | Where-Object { $_.ext -eq "m4a" -or $_.acodec -match "^mp4a" } | Sort-Object @{Expression={[double]($_.abr)}; Descending=$true}, @{Expression={[double]($_.tbr)}; Descending=$true} | Select-Object -First 1
    $muxAudio = if ($bestM4aAudio) { $bestM4aAudio } else { $bestAudio }
    $muxAudioSize = Get-EstimatedFormatSize -Format $muxAudio -DurationSec $durationSec

    # Compute quality dimension (short side for vertical Shorts compatibility)
    $enrichedVideos = foreach ($v in $videoStreams) {
        $w = if ($v.width) { [int]$v.width } else { 0 }
        $h = [int]$v.height
        $qRes = if ($w -gt 0 -and $h -gt 0) { [Math]::Min($w, $h) } else { $h }
        $isVertical = ($w -gt 0 -and $h -gt $w)
        [PSCustomObject]@{
            Format     = $v
            QualityRes = $qRes
            RawHeight  = $h
            RawWidth   = $w
            IsVertical = $isVertical
            Fps        = if ($v.fps) { [int][Math]::Round([double]$v.fps) } else { 0 }
            Tbr        = if ($v.tbr) { [double]$v.tbr } else { 0.0 }
        }
    }

    $standardTiers = @(2160, 1440, 1080, 720, 480, 360, 240, 144)
    $mp4Options = @()
    $maxDetectedRes = 0

    if ($enrichedVideos.Count -gt 0) {
        $maxDetectedRes = ($enrichedVideos | Measure-Object -Property QualityRes -Maximum).Maximum
    }

    foreach ($tier in $standardTiers) {
        # Match streams belonging to this tier bucket
        $lowerBound = switch ($tier) {
            2160 { 2000 }
            1440 { 1350 }
            1080 { 950 }
            720  { 650 }
            480  { 430 }
            360  { 320 }
            240  { 200 }
            default { 1 }
        }
        $upperBound = switch ($tier) {
            2160 { 9999 }
            1440 { 1999 }
            1080 { 1349 }
            720  { 949 }
            480  { 649 }
            360  { 429 }
            240  { 319 }
            default { 199 }
        }

        $candidates = @($enrichedVideos | Where-Object { $_.QualityRes -ge $lowerBound -and $_.QualityRes -le $upperBound })
        if ($candidates.Count -eq 0) { continue }

        $bestVid = $candidates | Sort-Object `
            @{Expression={$_.QualityRes}; Descending=$true}, `
            @{Expression={$_.Fps}; Descending=$true}, `
            @{Expression={$_.Tbr}; Descending=$true} | Select-Object -First 1

        $vidSize = Get-EstimatedFormatSize -Format $bestVid.Format -DurationSec $durationSec
        $totalSize = if ($bestVid.Format.acodec -and $bestVid.Format.acodec -ne "none") { $vidSize } else { $vidSize + $muxAudioSize }

        $fpsTag = if ($bestVid.Fps -ge 45) { "$($bestVid.Fps)fps" } elseif ($bestVid.Fps -gt 0) { "$($bestVid.Fps)fps" } else { "" }
        $codecTag = Get-CodecLabel -Codec $bestVid.Format.vcodec
        $hdrTag = if ($bestVid.Format.dynamic_range -and $bestVid.Format.dynamic_range -ne "SDR") { $bestVid.Format.dynamic_range } else { "" }
        $vertTag = if ($bestVid.IsVertical) { "Vertikal" } else { "" }

        $details = @($fpsTag, $codecTag, $hdrTag, $vertTag) | Where-Object { $_ -ne "" }
        $mp4Options += [PSCustomObject]@{
            Type        = "MP4"
            Tier        = $tier
            Label       = (Get-ResolutionTierLabel -Res $tier)
            MaxHeight   = $bestVid.RawHeight
            FormatId    = $bestVid.Format.format_id
            MuxAudioId  = if ($muxAudio) { $muxAudio.format_id } else { "" }
            Details     = ($details -join ", ")
            SizeText    = (Format-Bytes -Bytes $totalSize)
        }
    }

    # Build MP3 quality options
    $sourceAudioDesc = "Tidak terdeteksi"
    $sourceAbr = 0
    if ($bestAudio) {
        $aCodec = Get-CodecLabel -Codec $bestAudio.acodec
        $sourceAbr = if ($bestAudio.abr) { [int][Math]::Round([double]$bestAudio.abr) } elseif ($bestAudio.tbr) { [int][Math]::Round([double]$bestAudio.tbr) } else { 0 }
        $asrText = if ($bestAudio.asr) { "$([int]$bestAudio.asr) Hz" } else { "" }
        $sourceAudioDesc = if ($sourceAbr -gt 0) { "$aCodec ~$sourceAbr kbps" } else { $aCodec }
        if ($asrText) { $sourceAudioDesc += " ($asrText)" }
    }

    $mp3Tiers = Get-Mp3TierDefinitions

    $mp3Options = @()
    foreach ($t in $mp3Tiers) {
        $estBytes = if ($durationSec -gt 0) { ($t.ApproxKbps * 1000.0 / 8.0) * $durationSec } else { 0 }
        $mp3Options += [PSCustomObject]@{
            Type     = "MP3"
            Label    = $t.Label
            Quality  = $t.Quality
            Details  = $t.Note
            SizeText = (Format-Bytes -Bytes $estBytes)
        }
    }

    return [PSCustomObject]@{
        Success         = $true
        Meta            = $meta
        MaxRes          = $maxDetectedRes
        Has4K           = ($maxDetectedRes -ge 2160)
        SourceAudioDesc = $sourceAudioDesc
        SourceAbr       = $sourceAbr
        Mp4Options      = $mp4Options
        Mp3Options      = $mp3Options
    }
}

function Invoke-SelectedDownload {
    param(
        [string]$VideoUrl,
        [object]$Option,
        [string]$OutputDir,
        [hashtable]$Tools
    )
    if (-not (Test-Path $OutputDir)) {
        New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
    }

    $startTime = Get-Date
    $outTemplate = Join-Path $OutputDir "%(title).180B.%(ext)s"
    $args = Get-CommonYtDlpArgs -Tools $Tools
    $args += @("--windows-filenames", "-o", $outTemplate)

    if ($Option.Type -eq "MP4") {
        $h = [int]$Option.MaxHeight
        $fmtExpr = "bv*[height<=$h]+ba[ext=m4a]/bv*[height<=$h]+ba/b[height<=$h]"
        $args += @("-f", $fmtExpr, "--merge-output-format", "mp4", $VideoUrl)
    } else {
        $args += @(
            "-f", "ba/b",
            "-x",
            "--audio-format", "mp3",
            "--audio-quality", $Option.Quality,
            "--add-metadata",
            "--embed-thumbnail",
            $VideoUrl
        )
    }

    Write-Host ""
    Write-Host "Memulai download: $($Option.Label)..." -ForegroundColor Cyan
    Write-Host "Folder tujuan   : $OutputDir" -ForegroundColor DarkGray
    Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray

    & $Tools.YtDlp @args
    $exitCode = $LASTEXITCODE

    Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray
    if ($exitCode -ne 0) {
        Write-Host "[GAGAL] Proses download gagal (kode exit: $exitCode)." -ForegroundColor Red
        return [PSCustomObject]@{ Success = $false; FilePath = $null; SizeText = "-" }
    }

    $extFilter = if ($Option.Type -eq "MP4") { "*.mp4" } else { "*.mp3" }
    $recentFile = Get-ChildItem -Path $OutputDir -Filter $extFilter -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $startTime.AddSeconds(-2) } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1

    Write-Host "[SELESAI] Download berhasil!" -ForegroundColor Green
    $savedPath = $null
    $savedSize = "-"
    if ($recentFile) {
        $savedPath = $recentFile.FullName
        $savedSize = Format-Bytes -Bytes $recentFile.Length
        Write-Host ("  File   : {0}" -f $savedPath) -ForegroundColor White
        Write-Host ("  Ukuran : {0}" -f $savedSize) -ForegroundColor Gray
    }
    return [PSCustomObject]@{ Success = $true; FilePath = $savedPath; SizeText = $savedSize }
}

function Show-VideoCompatibilityMenu {
    param(
        [PSCustomObject]$Analysis,
        [string]$OutputDir,
        [hashtable]$Tools,
        [string]$BatchBanner = "",
        [switch]$AllowChangeFolder,
        [string]$CancelLabel = "[N] Ganti Link Lain"
    )
    while ($true) {
        Show-Header -OutputDir $OutputDir -Tools $Tools
        if ($BatchBanner) {
            Write-Host ("  " + $BatchBanner) -ForegroundColor Yellow
        }
        $m = $Analysis.Meta
        $channelName = if ($m.channel) { $m.channel } elseif ($m.uploader) { $m.uploader } else { "-" }
        $durText = if ($m.duration_string) { $m.duration_string } else { "-" }

        Write-Host ""
        Write-Host ("  Judul    : " + $m.title) -ForegroundColor White
        Write-Host ("  Channel  : " + $channelName + "   |   Durasi: " + $durText) -ForegroundColor Gray

        if ($m.is_live) {
            Write-Host "  [PERINGATAN] Video ini adalah Live Stream." -ForegroundColor Yellow
        }

        Write-Host ""
        Write-Host "  STATUS KOMPATIBILITAS LINK:" -ForegroundColor Cyan
        if ($Analysis.Has4K) {
            Write-Host "    Video : [MENDUKUNG 4K] Tersedia hingga 4K (2160p) untuk MP4." -ForegroundColor Green
        } elseif ($Analysis.MaxRes -gt 0) {
            $topLbl = Get-ResolutionTierLabel -Res $Analysis.MaxRes
            Write-Host ("    Video : Maksimal tersedia {0} (Tidak ada 4K pada video ini)." -f $topLbl) -ForegroundColor Yellow
        } else {
            Write-Host "    Video : Stream video tidak ditemukan." -ForegroundColor Red
        }
        Write-Host ("    Audio : Sumber asli {0} -> siap dikonversi ke MP3." -f $Analysis.SourceAudioDesc) -ForegroundColor Green

        $menuMap = @{}
        $idx = 1

        Write-Host ""
        Write-Host "  --- PILIHAN VIDEO (MP4) ----------------------------------------------" -ForegroundColor Cyan
        if ($Analysis.Mp4Options.Count -eq 0) {
            Write-Host "    (Tidak ada pilihan MP4 tersedia)" -ForegroundColor DarkGray
        } else {
            foreach ($opt in $Analysis.Mp4Options) {
                $menuMap["$idx"] = $opt
                $line = ("    [{0,2}] {1,-22} | {2,-24} | {3}" -f $idx, $opt.Label, $opt.Details, $opt.SizeText)
                Write-Host $line -ForegroundColor White
                $idx++
            }
        }

        Write-Host ""
        Write-Host "  --- PILIHAN AUDIO (MP3) ----------------------------------------------" -ForegroundColor Magenta
        foreach ($opt in $Analysis.Mp3Options) {
            $menuMap["$idx"] = $opt
            $line = ("    [{0,2}] {1,-22} | {2,-24} | {3}" -f $idx, $opt.Label, $opt.Details, $opt.SizeText)
            Write-Host $line -ForegroundColor White
            $idx++
        }

        Write-Host ""
        $footer = if ($AllowChangeFolder) {
            "  [F] Ubah Folder Simpan   $CancelLabel   [Q] Keluar"
        } else {
            "  $CancelLabel   [Q] Keluar"
        }
        Write-Host $footer -ForegroundColor DarkGray
        Write-Host ""
        $pick = (Read-Host "Pilih nomor format").Trim()

        if ($pick -match "^[Qq]$") {
            return [PSCustomObject]@{ Action = "Quit" }
        } elseif ($pick -match "^[Nn]$") {
            return [PSCustomObject]@{ Action = "Back" }
        } elseif ($AllowChangeFolder -and $pick -match "^[Ff]$") {
            return [PSCustomObject]@{ Action = "ChangeFolder" }
        } elseif ($menuMap.ContainsKey($pick)) {
            return [PSCustomObject]@{ Action = "Selected"; Option = $menuMap[$pick] }
        } else {
            Write-Host "Pilihan tidak dikenali." -ForegroundColor Red
            Start-Sleep -Seconds 1
        }
    }
}

function Select-BatchUniformFormat {
    param(
        [PSCustomObject]$Config,
        [hashtable]$Tools,
        [int]$ValidCount,
        [bool]$AllowPerVideo
    )
    $mp4Tiers = @(2160, 1440, 1080, 720, 480, 360, 240, 144)
    $mp3Tiers = Get-Mp3TierDefinitions

    while ($true) {
        Show-Header -OutputDir $Config.OutputDir -Tools $Tools
        Write-Host ""
        Write-Host ("  MODE BATCH: Pilih Target Format untuk {0} Link" -f $ValidCount) -ForegroundColor Yellow
        Write-Host "  (Jika video di antrian maksimalnya di bawah target, otomatis turun ke" -ForegroundColor DarkGray
        Write-Host "   resolusi tertinggi yang tersedia pada video tersebut)" -ForegroundColor DarkGray

        $menuMap = @{}
        $idx = 1

        Write-Host ""
        Write-Host "  --- TARGET VIDEO (MP4) -----------------------------------------------" -ForegroundColor Cyan
        foreach ($tier in $mp4Tiers) {
            $opt = [PSCustomObject]@{
                Type      = "MP4"
                Tier      = $tier
                Label     = (Get-ResolutionTierLabel -Res $tier)
                MaxHeight = $tier
            }
            $menuMap["$idx"] = $opt
            Write-Host ("    [{0,2}] {1}" -f $idx, $opt.Label) -ForegroundColor White
            $idx++
        }

        Write-Host ""
        Write-Host "  --- TARGET AUDIO (MP3) -----------------------------------------------" -ForegroundColor Magenta
        foreach ($t in $mp3Tiers) {
            $opt = [PSCustomObject]@{
                Type    = "MP3"
                Label   = $t.Label
                Quality = $t.Quality
            }
            $menuMap["$idx"] = $opt
            Write-Host ("    [{0,2}] {1,-16} | {2}" -f $idx, $opt.Label, $t.Note) -ForegroundColor White
            $idx++
        }

        Write-Host ""
        if ($AllowPerVideo) {
            Write-Host "  [P] Pilih Format Berbeda per Link   [F] Ubah Folder   [K] Kembali   [Q] Keluar" -ForegroundColor DarkGray
        } else {
            Write-Host "  [F] Ubah Folder Simpan   [K] Kembali ke Antrian   [Q] Keluar" -ForegroundColor DarkGray
        }
        Write-Host ""
        $pick = (Read-Host "Pilihan format batch").Trim()

        if ($pick -match "^[Qq]$") {
            return [PSCustomObject]@{ Action = "Quit" }
        } elseif ($pick -match "^[Kk]$") {
            return [PSCustomObject]@{ Action = "Back" }
        } elseif ($pick -match "^[Ff]$") {
            $newDir = Select-OutputFolder -CurrentDir $Config.OutputDir
            if ($newDir -ne $Config.OutputDir) {
                $Config.OutputDir = $newDir
                Save-AppConfig -Config $Config
                if (-not (Test-Path $Config.OutputDir)) {
                    New-Item -ItemType Directory -Force -Path $Config.OutputDir | Out-Null
                }
            }
        } elseif ($AllowPerVideo -and $pick -match "^[Pp]$") {
            return [PSCustomObject]@{ Action = "PerVideo" }
        } elseif ($menuMap.ContainsKey($pick)) {
            return [PSCustomObject]@{ Action = "Uniform"; Option = $menuMap[$pick] }
        } else {
            Write-Host "Pilihan tidak dikenali." -ForegroundColor Red
            Start-Sleep -Seconds 1
        }
    }
}

function Start-BatchMode {
    param(
        [PSCustomObject]$Config,
        [hashtable]$Tools,
        [string[]]$InitialUrls = @()
    )

    $queue = New-Object System.Collections.Generic.List[string]
    foreach ($u in $InitialUrls) {
        if ($u -and -not $queue.Contains($u)) { $queue.Add($u) }
    }

    while ($true) {
        Show-Header -OutputDir $Config.OutputDir -Tools $Tools
        $clipUrls = @(Get-ClipboardYouTubeUrls)

        Write-Host ""
        Write-Host ("  MODE BATCH DOWNLOAD - Antrian Link ({0} link)" -f $queue.Count) -ForegroundColor Yellow
        Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray

        if ($queue.Count -eq 0) {
            Write-Host "  (Antrian masih kosong)" -ForegroundColor DarkGray
        } else {
            for ($i = 0; $i -lt $queue.Count; $i++) {
                Write-Host ("  [{0,2}] {1}" -f ($i + 1), (Truncate-Text -Text $queue[$i] -MaxLen 64)) -ForegroundColor White
            }
        }

        Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  Cara menambah link:" -ForegroundColor Cyan
        Write-Host "    - Tempel 1 link (atau beberapa link dipisah spasi/koma) lalu Enter" -ForegroundColor Gray
        Write-Host "    - Atau masukkan path file .txt berisi daftar link" -ForegroundColor Gray
        if ($clipUrls.Count -gt 0) {
            Write-Host ("    - [V] Tempel {0} link YouTube dari Clipboard (mendukung multi-baris!)" -f $clipUrls.Count) -ForegroundColor Green
        } else {
            Write-Host "    - [V] Ambil link dari Clipboard" -ForegroundColor DarkGray
        }
        Write-Host ""
        Write-Host "  Aksi: [L] Lanjut Pilih Kualitas  |  [H] Hapus Nomor  |  [C] Kosongkan  |  [K] Kembali" -ForegroundColor DarkGray
        Write-Host ""

        $entry = (Read-Host "Tambah link / Perintah").Trim()

        if ($entry -match "^[Kk]$") {
            return "MainMenu"
        } elseif ($entry -match "^[Qq]$") {
            return "Quit"
        } elseif ($entry -match "^[Cc]$") {
            $queue.Clear()
            continue
        } elseif ($entry -match "^[Hh]$") {
            if ($queue.Count -eq 0) { continue }
            $numStr = (Read-Host "Masukkan nomor yang ingin dihapus (mis. 2)").Trim()
            $num = 0
            if ([int]::TryParse($numStr, [ref]$num) -and $num -ge 1 -and $num -le $queue.Count) {
                $queue.RemoveAt($num - 1)
            } else {
                Write-Host "Nomor tidak valid." -ForegroundColor Red
                Start-Sleep -Seconds 1
            }
            continue
        } elseif ($entry -match "^[Vv]$") {
            if ($clipUrls.Count -eq 0) {
                Write-Host "Tidak ada link YouTube di clipboard." -ForegroundColor Yellow
                Start-Sleep -Seconds 1
                continue
            }
            $added = 0
            foreach ($u in $clipUrls) {
                if (-not $queue.Contains($u)) {
                    $queue.Add($u)
                    $added++
                }
            }
            Write-Host ("Ditambahkan {0} link dari clipboard." -f $added) -ForegroundColor Green
            Start-Sleep -Milliseconds 800
            continue
        } elseif ($entry -match "^[Ll]$") {
            if ($queue.Count -eq 0) {
                Write-Host "Tambahkan minimal 1 link terlebih dahulu." -ForegroundColor Yellow
                Start-Sleep -Seconds 1
                continue
            }

            # Ask whether to pre-analyze all links or pick uniform format immediately
            Show-Header -OutputDir $Config.OutputDir -Tools $Tools
            Write-Host ""
            Write-Host ("  Siap memproses {0} link di antrian:" -f $queue.Count) -ForegroundColor Yellow
            Write-Host ""
            Write-Host "  [1] Analisis Kompatibilitas Semua Link dulu (Recommended)" -ForegroundColor White
            Write-Host "      -> Cek video mana yang bisa 4K/1080p/144p, kualitas audio MP3," -ForegroundColor DarkGray
            Write-Host "         serta opsi pilih format berbeda per link" -ForegroundColor DarkGray
            Write-Host "  [2] Langsung Pilih 1 Format Seragam untuk Semua Link (Mode Cepat)" -ForegroundColor White
            Write-Host "  [0] Kembali edit antrian" -ForegroundColor DarkGray
            Write-Host ""
            $modePick = (Read-Host "Pilihan").Trim()
            if ($modePick -eq "0" -or $modePick -eq "") { continue }

            $items = @()
            $didAnalyze = ($modePick -eq "1")

            if ($didAnalyze) {
                Show-Header -OutputDir $Config.OutputDir -Tools $Tools
                Write-Host ""
                Write-Host ("Menganalisis kompatibilitas {0} link..." -f $queue.Count) -ForegroundColor Cyan
                Write-Host ""
                for ($i = 0; $i -lt $queue.Count; $i++) {
                    $u = $queue[$i]
                    Write-Host ("  [{0}/{1}] {2}" -f ($i + 1), $queue.Count, (Truncate-Text -Text $u -MaxLen 55)) -ForegroundColor Gray
                    $an = Get-VideoAnalysis -VideoUrl $u -Tools $Tools
                    if ($an.Success) {
                        $topResTxt = if ($an.MaxRes -gt 0) { Get-ResolutionTierLabel -Res $an.MaxRes } else { "Audio Only" }
                        Write-Host ("        -> OK | {0} | Max: {1} | Audio: {2}" -f (Truncate-Text -Text $an.Meta.title -MaxLen 32), $topResTxt, $an.SourceAudioDesc) -ForegroundColor Green
                    } else {
                        Write-Host ("        -> GAGAL: {0}" -f (Truncate-Text -Text $an.Error -MaxLen 55)) -ForegroundColor Red
                    }
                    $items += [PSCustomObject]@{
                        Url      = $u
                        Analysis = $an
                        Option   = $null
                    }
                }

                $validItems = @($items | Where-Object { $_.Analysis.Success })
                if ($validItems.Count -eq 0) {
                    Write-Host ""
                    Write-Host "Semua link gagal dianalisis." -ForegroundColor Red
                    Read-Host "Tekan Enter untuk kembali ke antrian"
                    continue
                }

                Write-Host ""
                Write-Host ("Ringkasan: {0} dari {1} link valid dan siap diunduh." -f $validItems.Count, $items.Count) -ForegroundColor Cyan
                Read-Host "Tekan Enter untuk lanjut memilih format"
            } else {
                foreach ($u in $queue) {
                    $items += [PSCustomObject]@{
                        Url      = $u
                        Analysis = $null
                        Option   = $null
                    }
                }
                $validItems = $items
            }

            $fmtSel = Select-BatchUniformFormat -Config $Config -Tools $Tools -ValidCount $validItems.Count -AllowPerVideo $didAnalyze
            if ($fmtSel.Action -eq "Quit") { return "Quit" }
            if ($fmtSel.Action -eq "Back") { continue }

            if ($fmtSel.Action -eq "Uniform") {
                foreach ($it in $validItems) {
                    $chosenOpt = $fmtSel.Option
                    if ($chosenOpt.Type -eq "MP4" -and $it.Analysis -and $it.Analysis.Mp4Options.Count -gt 0) {
                        # Use exact MaxHeight from analysis (handles vertical Shorts accurately!)
                        $matched = $it.Analysis.Mp4Options | Where-Object { $_.Tier -le $chosenOpt.Tier } | Select-Object -First 1
                        if (-not $matched) {
                            $matched = $it.Analysis.Mp4Options | Select-Object -Last 1
                        }
                        if ($matched) { $chosenOpt = $matched }
                    }
                    $it.Option = $chosenOpt
                }
            } elseif ($fmtSel.Action -eq "PerVideo") {
                $cancelledPerVideo = $false
                for ($j = 0; $j -lt $validItems.Count; $j++) {
                    $it = $validItems[$j]
                    $banner = ("PILIH FORMAT ITEM {0} DARI {1}" -f ($j + 1), $validItems.Count)
                    $pickRes = Show-VideoCompatibilityMenu -Analysis $it.Analysis -OutputDir $Config.OutputDir -Tools $Tools -BatchBanner $banner -CancelLabel "[N] Batal ke Antrian"
                    if ($pickRes.Action -eq "Quit") { return "Quit" }
                    if ($pickRes.Action -eq "Back") {
                        $cancelledPerVideo = $true
                        break
                    }
                    $it.Option = $pickRes.Option
                }
                if ($cancelledPerVideo) { continue }
            }

            # Execute Batch Downloads
            Show-Header -OutputDir $Config.OutputDir -Tools $Tools
            Write-Host ""
            Write-Host ("MEMULAI BATCH DOWNLOAD ({0} item)..." -f $validItems.Count) -ForegroundColor Cyan
            Write-Host ""

            $results = @()
            for ($k = 0; $k -lt $validItems.Count; $k++) {
                $it = $validItems[$k]
                $titleLabel = if ($it.Analysis) { $it.Analysis.Meta.title } else { $it.Url }
                Write-Host ("==================== [{0}/{1}] ====================" -f ($k + 1), $validItems.Count) -ForegroundColor Yellow
                Write-Host ("Target: {0}" -f (Truncate-Text -Text $titleLabel -MaxLen 65)) -ForegroundColor White

                $dl = Invoke-SelectedDownload -VideoUrl $it.Url -Option $it.Option -OutputDir $Config.OutputDir -Tools $Tools
                $results += [PSCustomObject]@{
                    Title    = $titleLabel
                    Option   = $it.Option.Label
                    Success  = $dl.Success
                    FilePath = $dl.FilePath
                    SizeText = $dl.SizeText
                }
                Write-Host ""
            }

            # Batch Summary
            $okCount = @($results | Where-Object { $_.Success }).Count
            $failCount = $results.Count - $okCount

            Show-Header -OutputDir $Config.OutputDir -Tools $Tools
            Write-Host ""
            Write-Host "  RINGKASAN BATCH DOWNLOAD" -ForegroundColor Cyan
            Write-Host ("  Berhasil : {0}   |   Gagal : {1}" -f $okCount, $failCount) -ForegroundColor $(if ($failCount -eq 0) { "Green" } else { "Yellow" })
            Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray
            foreach ($r in $results) {
                if ($r.Success) {
                    $nameDisp = if ($r.FilePath) { [System.IO.Path]::GetFileName($r.FilePath) } else { $r.Title }
                    Write-Host ("  [OK]    {0} ({1}, {2})" -f (Truncate-Text -Text $nameDisp -MaxLen 45), $r.Option, $r.SizeText) -ForegroundColor Green
                } else {
                    Write-Host ("  [GAGAL] {0} ({1})" -f (Truncate-Text -Text $r.Title -MaxLen 45), $r.Option) -ForegroundColor Red
                }
            }
            Write-Host "------------------------------------------------------------------------" -ForegroundColor DarkGray
            Write-Host ""
            Write-Host "Langkah selanjutnya:" -ForegroundColor Yellow
            Write-Host "  [1] Buka Folder Hasil Download"
            Write-Host "  [2] Buat Antrian Batch Baru"
            Write-Host "  [3] Kembali ke Menu Utama"
            Write-Host "  [0] Keluar"
            $after = (Read-Host "Pilihan").Trim()
            if ($after -eq "1") {
                Start-Process explorer.exe $Config.OutputDir
                return "MainMenu"
            } elseif ($after -eq "2") {
                $queue.Clear()
                continue
            } elseif ($after -eq "0") {
                return "Quit"
            } else {
                return "MainMenu"
            }
        } else {
            # Check if entry is a .txt file path
            $cleanPath = $entry.Trim('"')
            if ($cleanPath -match "\.txt$" -and (Test-Path $cleanPath)) {
                $fileContent = Get-Content -Path $cleanPath -Raw -Encoding UTF8
                $fileUrls = @(Extract-UrlsFromText -Text $fileContent)
                $added = 0
                foreach ($u in $fileUrls) {
                    if (-not $queue.Contains($u)) { $queue.Add($u); $added++ }
                }
                Write-Host ("Diimpor {0} link dari file." -f $added) -ForegroundColor Green
                Start-Sleep -Milliseconds 900
                continue
            }

            $extracted = @(Extract-UrlsFromText -Text $entry)
            if ($extracted.Count -gt 0) {
                $added = 0
                foreach ($u in $extracted) {
                    if (-not $queue.Contains($u)) { $queue.Add($u); $added++ }
                }
                if ($added -eq 0) {
                    Write-Host "Link sudah ada di dalam antrian." -ForegroundColor Yellow
                    Start-Sleep -Milliseconds 800
                }
            } else {
                Write-Host "Input tidak dikenali. Tempel URL http/https atau perintah [V/L/H/C/K]." -ForegroundColor Red
                Start-Sleep -Seconds 1
            }
        }
    }
}

# --- Main Loop ---
function Start-YTDownloaderApp {
    param([string]$InitialUrl = "")

    $config = Load-AppConfig
    if (-not (Test-Path $config.OutputDir)) {
        try { New-Item -ItemType Directory -Force -Path $config.OutputDir | Out-Null } catch {}
    }

    $tools = @{
        YtDlp  = Resolve-ToolPath -ExeName "yt-dlp.exe" -LocalBinDir $BinDir
        Ffmpeg = Resolve-ToolPath -ExeName "ffmpeg.exe" -LocalBinDir $BinDir
        Deno   = Resolve-ToolPath -ExeName "deno.exe" -LocalBinDir $BinDir
        Node   = Resolve-ToolPath -ExeName "node.exe" -LocalBinDir $BinDir
    }

    if (-not $tools.YtDlp -or -not $tools.Ffmpeg) {
        Show-Header -OutputDir $config.OutputDir -Tools $tools
        Write-Host ""
        Write-Host "[ERROR] Komponen inti tidak lengkap:" -ForegroundColor Red
        if (-not $tools.YtDlp)  { Write-Host "  - yt-dlp.exe tidak ditemukan di $BinDir atau PATH" -ForegroundColor Red }
        if (-not $tools.Ffmpeg) { Write-Host "  - ffmpeg.exe tidak ditemukan di $BinDir atau PATH" -ForegroundColor Red }
        Write-Host ""
        Write-Host "Silakan jalankan ulang Install.bat untuk melengkapi komponen." -ForegroundColor Yellow
        Read-Host "Tekan Enter untuk keluar"
        exit 1
    }

    $currentUrl = $InitialUrl.Trim()

    while ($true) {
        if (-not $currentUrl) {
            Show-Header -OutputDir $config.OutputDir -Tools $tools
            $clipUrls = @(Get-ClipboardYouTubeUrls)

            Write-Host ""
            Write-Host "Masukkan Link Video YouTube:" -ForegroundColor Yellow
            if ($clipUrls.Count -eq 1) {
                Write-Host "  [Clipboard] " -NoNewline -ForegroundColor Green
                Write-Host $clipUrls[0] -ForegroundColor White
                Write-Host "  (Tekan Enter langsung untuk analisis link ini, atau [B] untuk Mode Batch)" -ForegroundColor DarkGray
            } elseif ($clipUrls.Count -gt 1) {
                Write-Host ("  [Clipboard] Terdeteksi {0} link YouTube sekaligus!" -f $clipUrls.Count) -ForegroundColor Green
                Write-Host "  (Tekan Enter langsung untuk masuk Mode Batch dengan semua link tersebut)" -ForegroundColor DarkGray
            }
            Write-Host ""
            Write-Host "  Mode & Perintah:" -ForegroundColor DarkGray
            Write-Host "    [B] Batch Download (Banyak Link)   [F] Ubah Folder Simpan" -ForegroundColor DarkGray
            Write-Host "    [O] Buka Folder   [U] Update yt-dlp   [Q] Keluar" -ForegroundColor DarkGray
            Write-Host ""

            $inputVal = (Read-Host "Link / Perintah").Trim()

            if ($inputVal -eq "" -and $clipUrls.Count -eq 1) {
                $currentUrl = $clipUrls[0]
            } elseif ($inputVal -eq "" -and $clipUrls.Count -gt 1) {
                $batchOutcome = Start-BatchMode -Config $config -Tools $tools -InitialUrls $clipUrls
                if ($batchOutcome -eq "Quit") { break }
                continue
            } elseif ($inputVal -match "^[Bb]$") {
                $batchOutcome = Start-BatchMode -Config $config -Tools $tools
                if ($batchOutcome -eq "Quit") { break }
                continue
            } elseif ($inputVal -match "^[Qq]$") {
                break
            } elseif ($inputVal -match "^[Ff]$") {
                $newDir = Select-OutputFolder -CurrentDir $config.OutputDir
                if ($newDir -ne $config.OutputDir) {
                    $config.OutputDir = $newDir
                    Save-AppConfig -Config $config
                    if (-not (Test-Path $config.OutputDir)) {
                        New-Item -ItemType Directory -Force -Path $config.OutputDir | Out-Null
                    }
                }
                continue
            } elseif ($inputVal -match "^[Oo]$") {
                if (-not (Test-Path $config.OutputDir)) {
                    New-Item -ItemType Directory -Force -Path $config.OutputDir | Out-Null
                }
                Start-Process explorer.exe $config.OutputDir
                continue
            } elseif ($inputVal -match "^[Uu]$") {
                Write-Host ""
                Write-Host "Memeriksa pembaruan yt-dlp..." -ForegroundColor Cyan
                & $tools.YtDlp -U
                Write-Host ""
                Read-Host "Tekan Enter untuk kembali"
                continue
            } else {
                $typedUrls = @(Extract-UrlsFromText -Text $inputVal)
                if ($typedUrls.Count -gt 1) {
                    $batchOutcome = Start-BatchMode -Config $config -Tools $tools -InitialUrls $typedUrls
                    if ($batchOutcome -eq "Quit") { break }
                    continue
                } elseif ($typedUrls.Count -eq 1) {
                    $currentUrl = $typedUrls[0]
                } else {
                    Write-Host ""
                    Write-Host "Link tidak valid. Pastikan diawali http:// atau https://." -ForegroundColor Red
                    Start-Sleep -Seconds 2
                    continue
                }
            }
        }

        Show-Header -OutputDir $config.OutputDir -Tools $tools
        Write-Host ""
        Write-Host "Menganalisis link & kompatibilitas format..." -ForegroundColor Cyan
        Write-Host ("URL: " + $currentUrl) -ForegroundColor DarkGray
        if ($currentUrl -match "[\?&]list=") {
            Write-Host "Catatan: Parameter playlist terdeteksi; mode single video aktif." -ForegroundColor DarkYellow
        }

        $analysis = Get-VideoAnalysis -VideoUrl $currentUrl -Tools $tools
        if (-not $analysis.Success) {
            Write-Host ""
            Write-Host "[GAGAL ANALISIS]" -ForegroundColor Red
            Write-Host $analysis.Error -ForegroundColor Yellow
            Write-Host ""
            $currentUrl = ""
            Read-Host "Tekan Enter untuk input link lain"
            continue
        }

        # Format selection loop for the analyzed video
        $stayOnVideo = $true
        while ($stayOnVideo) {
            $pickRes = Show-VideoCompatibilityMenu -Analysis $analysis -OutputDir $config.OutputDir -Tools $tools -AllowChangeFolder
            if ($pickRes.Action -eq "Quit") {
                exit 0
            } elseif ($pickRes.Action -eq "Back") {
                $currentUrl = ""
                $stayOnVideo = $false
            } elseif ($pickRes.Action -eq "ChangeFolder") {
                $newDir = Select-OutputFolder -CurrentDir $config.OutputDir
                if ($newDir -ne $config.OutputDir) {
                    $config.OutputDir = $newDir
                    Save-AppConfig -Config $config
                    if (-not (Test-Path $config.OutputDir)) {
                        New-Item -ItemType Directory -Force -Path $config.OutputDir | Out-Null
                    }
                }
            } elseif ($pickRes.Action -eq "Selected") {
                [void](Invoke-SelectedDownload -VideoUrl $currentUrl -Option $pickRes.Option -OutputDir $config.OutputDir -Tools $tools)

                Write-Host ""
                Write-Host "Langkah selanjutnya:" -ForegroundColor Yellow
                Write-Host "  [1] Buka Folder Hasil Download"
                Write-Host "  [2] Download Link YouTube Lain"
                Write-Host "  [3] Download Format Lain dari Video Ini"
                Write-Host "  [0] Keluar"
                $after = (Read-Host "Pilihan").Trim()
                if ($after -eq "1") {
                    Start-Process explorer.exe $config.OutputDir
                    $currentUrl = ""
                    $stayOnVideo = $false
                } elseif ($after -eq "2") {
                    $currentUrl = ""
                    $stayOnVideo = $false
                } elseif ($after -eq "0") {
                    exit 0
                }
            }
        }
    }
}

if ($MyInvocation.InvocationName -ne ".") {
    try {
        Start-YTDownloaderApp -InitialUrl $Url
    } catch {
        Write-Host ""
        Write-Host ("[ERROR TIDAK TERDUGA] " + $_.Exception.Message) -ForegroundColor Red
        Read-Host "Tekan Enter untuk keluar"
        exit 1
    }
}
