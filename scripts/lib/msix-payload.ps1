# Validate actual uncompressed MSIX payload bytes against the signed block map.
# Does not extract files, modify the package, or change installed applications.
function Test-MsixPayload {
  param([Parameter(Mandatory = $true)][string]$Path)

  Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
  $archive = [IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($Path))
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $entries = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $archive.Entries) {
      if ($entry.FullName.EndsWith('/')) { continue }
      # MakeAppx uses OPC names: e.g. @scope is stored as %40scope in the ZIP.
      $name = [Uri]::UnescapeDataString($entry.FullName).Replace('/', '\')
      if ($entries.ContainsKey($name)) { throw "duplicate MSIX payload name: $name" }
      $entries.Add($name, $entry)
    }
    if (-not $entries.ContainsKey('AppxBlockMap.xml')) { throw 'MSIX block map is missing' }
    $reader = [IO.StreamReader]::new($entries['AppxBlockMap.xml'].Open())
    try {
      $map = [xml]::new()
      $map.XmlResolver = $null
      $map.LoadXml($reader.ReadToEnd())
    } finally { $reader.Dispose() }
    if ($map.DocumentElement.NamespaceURI -ne 'http://schemas.microsoft.com/appx/2010/blockmap' -or
        $map.DocumentElement.HashMethod -ne 'http://www.w3.org/2001/04/xmlenc#sha256') {
      throw 'unsupported MSIX block map format or hash method'
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $fileCount = 0
    $blockCount = 0
    $buffer = New-Object byte[] 65536
    foreach ($file in $map.DocumentElement.File) {
      $name = [string]$file.Name
      if (-not $seen.Add($name)) { throw "duplicate MSIX block map file: $name" }
      if (-not $entries.ContainsKey($name)) { throw "MSIX payload is missing: $name" }
      $entry = $entries[$name]
      $size = [long]$file.Size
      if ($size -lt 0 -or $entry.Length -ne $size) { throw "MSIX payload size mismatch: $name" }
      $stream = $entry.Open()
      try {
        $remaining = $size
        $index = 0
        foreach ($block in $file.Block) {
          if ($remaining -le 0) { throw "extra MSIX block: $name block=$index" }
          $length = [int][Math]::Min(65536, $remaining)
          $read = 0
          while ($read -lt $length) {
            $count = $stream.Read($buffer, $read, $length - $read)
            if ($count -eq 0) { throw "truncated MSIX payload: $name block=$index" }
            $read += $count
          }
          $actual = [Convert]::ToBase64String($sha.ComputeHash($buffer, 0, $length))
          if ($actual -cne [string]$block.Hash) { throw "MSIX block hash mismatch: $name block=$index" }
          $remaining -= $length
          $index++
          $blockCount++
        }
        if ($remaining -ne 0 -or $stream.ReadByte() -ne -1) { throw "incomplete MSIX block map: $name" }
      } finally { $stream.Dispose() }
      $fileCount++
    }
    if ($fileCount -eq 0) { throw 'MSIX block map contains no payload files' }
    foreach ($name in $entries.Keys) {
      if ($name -notin @('AppxBlockMap.xml', 'AppxSignature.p7x', '[Content_Types].xml', 'AppxMetadata\CodeIntegrity.cat') -and -not $seen.Contains($name)) {
        throw "unmapped MSIX payload: $name"
      }
    }
    [pscustomobject]@{ Files = $fileCount; Blocks = $blockCount }
  } finally {
    $sha.Dispose()
    $archive.Dispose()
  }
}

function Get-DesktopArchiveHashes {
  param([string]$Root)
  $resources = Join-Path $Root 'app\resources'
  $app = Join-Path $resources 'app.asar'
  $view = Join-Path $resources 'webview.asar'
  if (-not (Test-Path -LiteralPath $app -PathType Leaf)) { throw "Missing app.asar in $Root" }
  $appHash = (Get-FileHash -LiteralPath $app -Algorithm SHA256 -ErrorAction Stop).Hash
  $viewHash = '-'
  if (Test-Path -LiteralPath $view) {
    if (-not (Test-Path -LiteralPath $view -PathType Leaf)) { throw "Invalid webview.asar in $Root" }
    $viewHash = (Get-FileHash -LiteralPath $view -Algorithm SHA256 -ErrorAction Stop).Hash
  }
  return "$appHash $viewHash"
}

# Fresh copies and recovery packages must match the source byte for byte.
# Only a reused workspace may contain the output of a prior successful build.
function Assert-DesktopArchiveCopy {
  param([string]$SourceRoot, [string]$DestinationRoot, [string]$ReuseRecord, [switch]$PassThru)
  $original = Get-DesktopArchiveHashes $SourceRoot
  $copy = Get-DesktopArchiveHashes $DestinationRoot
  if ($original -cne $copy) {
    if ($ReuseRecord) {
      if ($original.EndsWith(' -') -ne $copy.EndsWith(' -') -or
          -not (Test-Path -LiteralPath $ReuseRecord -PathType Leaf) -or
          [IO.File]::ReadAllText($ReuseRecord) -cne "v1 $original $copy") {
        throw 'Unverified working ASAR files. Use a fresh -OutputRoot or -ForceRebuild to rebuild the work copy.'
      }
    } elseif ($original.EndsWith(' -') -and -not $copy.EndsWith(' -')) {
      throw 'Unexpected copied archive: webview.asar'
    } elseif ($original.Split(' ')[0] -cne $copy.Split(' ')[0]) {
      throw 'Package copy does not preserve the original app.asar bytes.'
    } else {
      throw 'Package copy does not preserve the original webview.asar bytes.'
    }
  }
  if ($PassThru) { return $original }
}

function Save-DesktopArchiveRecord {
  param([string]$Path, [string]$Original, [string]$DestinationRoot)
  $copy = Get-DesktopArchiveHashes $DestinationRoot
  if ($Original.EndsWith(' -') -ne $copy.EndsWith(' -')) { throw 'Desktop ASAR layout changed during the build.' }
  $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
  try {
    [IO.File]::WriteAllText($tmp, "v1 $Original $copy")
    if ([IO.File]::Exists($Path)) {
      [IO.File]::Replace($tmp, $Path, [NullString]::Value)
    } else {
      [IO.File]::Move($tmp, $Path)
    }
  } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}
