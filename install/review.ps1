# Build an offline viewer in the local app cache. Never edit the original
# laps or place their contents on a command line or in executable markup.
$ErrorActionPreference = 'Stop'
try {
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  $packed = Join-Path $PSScriptRoot 'Review PaceCoach.html'
  if (Test-Path -LiteralPath $packed -PathType Leaf) {
    $html = [IO.File]::ReadAllText($packed, $utf8)
  } else {
    # Git checkout or GitHub source ZIP.
    $root = Split-Path -Parent $PSScriptRoot
    $manifest = Join-Path $root 'manifest.ini'
    $match = Select-String -LiteralPath $manifest -Pattern '^VERSION\s*=\s*([0-9.]+)$' | Select-Object -First 1
    if (-not $match) { throw 'Extract the whole PaceCoach folder before starting a review.' }
    $version = $match.Matches[0].Groups[1].Value
    $html = [IO.File]::ReadAllText((Join-Path $root 'tools\review.html'), $utf8)
    $reader = [IO.File]::ReadAllText((Join-Path $root 'tools\session_reader.js'), $utf8)
    $template = [IO.File]::ReadAllText((Join-Path $root 'tools\replay.html'), $utf8)
    $chat = [IO.File]::ReadAllText((Join-Path $root 'tools\pit_chat.js'), $utf8)
    $player = [Convert]::ToBase64String($utf8.GetBytes($template.Replace('/*PIT_CHAT*/', $chat)))
    $html = $html.Replace('/*READER*/', $reader).Replace("/*PLAYER*/''", "'$player'").Replace("/*VERSION*/''", "'$version'")
  }

  $folder = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Assetto Corsa\PaceCoach'
  if (Test-Path -LiteralPath $folder -PathType Container) {
    $latest = Get-ChildItem -LiteralPath $folder -File -Filter '*.session.txt' |
      Where-Object { $_.Name -match '\.session\.txt$' -and $_.Length -gt 0 -and $_.Length -le 12MB } |
      Sort-Object -Property LastWriteTimeUtc -Descending | Select-Object -First 1
    if ($latest) {
      $recording = [Convert]::ToBase64String([IO.File]::ReadAllBytes($latest.FullName))
      $combo = Join-Path $folder ($latest.Name -replace '\.session\.txt$', '.txt')
      $teacher = ''
      if ((Test-Path -LiteralPath $combo -PathType Leaf) -and (Get-Item -LiteralPath $combo).Length -le 12MB) {
        $teacher = [Convert]::ToBase64String([IO.File]::ReadAllBytes($combo))
      }
      $html = $html.Replace('/*PRELOAD*/null', "['$recording','$teacher']")
      Write-Host ('Opening ' + $latest.Name)
    }
  }

  # Only the most recent review is cached. The release page remains empty.
  $cache = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PaceCoach'
  [IO.Directory]::CreateDirectory($cache) | Out-Null
  $path = Join-Path $cache 'Latest review.html'
  [IO.File]::WriteAllText($path, $html, $utf8)
  Start-Process -FilePath $path
} catch {
  Write-Host ('Could not open the review. ' + $_.Exception.Message) -ForegroundColor Yellow
  Write-Host 'Open Review PaceCoach.html in the extracted release and choose your .session.txt file.'
  exit 1
}
