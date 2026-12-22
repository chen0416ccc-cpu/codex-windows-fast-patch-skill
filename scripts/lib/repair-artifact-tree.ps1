# Windows PowerShell 5.1 needs extended paths for deep MSIX trees.
# Callers validate the exact run, ownership and allowed root before removal.
function ConvertTo-ExtendedPath {
  param([string]$Path)
  $fullPath = [IO.Path]::GetFullPath($Path)
  if ($fullPath.StartsWith('\\?\')) { return $fullPath }
  if ($fullPath.StartsWith('\\')) { return '\\?\UNC\' + $fullPath.Substring(2) }
  return '\\?\' + $fullPath
}

function Assert-NoReparsePointsRecursive {
  param([string]$Path)
  $pending = [Collections.Generic.Stack[string]]::new()
  $pending.Push((ConvertTo-ExtendedPath $Path))
  while ($pending.Count -gt 0) {
    $directory = $pending.Pop()
    try {
      $attributes = [IO.File]::GetAttributes($directory)
    } catch [IO.DirectoryNotFoundException] {
      continue
    } catch [IO.FileNotFoundException] {
      continue
    }
    if (-not ($attributes -band [IO.FileAttributes]::Directory)) {
      throw "Cleanup scan encountered a non-directory: $directory"
    }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
      throw "Cleanup found a reparse point; artifacts were retained: $directory"
    }
    try {
      $entries = [IO.Directory]::GetFileSystemEntries($directory)
    } catch [IO.DirectoryNotFoundException] {
      continue
    } catch [IO.FileNotFoundException] {
      continue
    }
    foreach ($entry in $entries) {
      try {
        $entryAttributes = [IO.File]::GetAttributes($entry)
      } catch [IO.DirectoryNotFoundException] {
        continue
      } catch [IO.FileNotFoundException] {
        continue
      }
      if ($entryAttributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Cleanup found a reparse point; artifacts were retained: $entry"
      }
      if ($entryAttributes -band [IO.FileAttributes]::Directory) {
        $pending.Push($entry)
      }
    }
  }
}

function Get-RepairTreeSnapshot {
  param([string]$Path)
  Assert-NoReparsePointsRecursive -Path $Path
  $pending = [Collections.Generic.Stack[string]]::new()
  $pending.Push((ConvertTo-ExtendedPath $Path))
  [long]$fileCount = 0
  [long]$directoryCount = 0
  [long]$bytes = 0
  while ($pending.Count -gt 0) {
    $directory = $pending.Pop()
    try {
      $entries = [IO.Directory]::GetFileSystemEntries($directory)
    } catch [IO.DirectoryNotFoundException] {
      continue
    }
    foreach ($entry in $entries) {
      try {
        $attributes = [IO.File]::GetAttributes($entry)
      } catch [IO.DirectoryNotFoundException] {
        continue
      } catch [IO.FileNotFoundException] {
        continue
      }
      if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Cleanup found a reparse point; artifacts were retained: $entry"
      }
      if ($attributes -band [IO.FileAttributes]::Directory) {
        $directoryCount++
        $pending.Push($entry)
      } else {
        $fileCount++
        $bytes += ([IO.FileInfo]::new($entry)).Length
      }
    }
  }
  return [pscustomobject]@{ Files = $fileCount; Directories = $directoryCount; Bytes = $bytes }
}

function Remove-DirectoryTreeRobust {
  param([string]$Path)
  $fullPath = [IO.Path]::GetFullPath($Path)
  $item = Get-Item -LiteralPath $fullPath -Force -ErrorAction Stop
  if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Cleanup target is not an ordinary directory: $fullPath"
  }
  Assert-NoReparsePointsRecursive -Path $fullPath
  $rootPath = ConvertTo-ExtendedPath $fullPath
  $pending = [Collections.Generic.Stack[string]]::new()
  $directories = [Collections.Generic.List[string]]::new()
  $pending.Push($rootPath)
  while ($pending.Count -gt 0) {
    $directory = $pending.Pop()
    try {
      $attributes = [IO.File]::GetAttributes($directory)
    } catch [IO.DirectoryNotFoundException] {
      continue
    } catch [IO.FileNotFoundException] {
      continue
    }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
      throw "Cleanup found a reparse point; artifacts were retained: $directory"
    }
    if (-not ($attributes -band [IO.FileAttributes]::Directory)) {
      throw "Cleanup encountered a non-directory: $directory"
    }
    $directories.Add($directory)
    try {
      $entries = [IO.Directory]::GetFileSystemEntries($directory)
    } catch [IO.DirectoryNotFoundException] {
      continue
    } catch [IO.FileNotFoundException] {
      continue
    }
    foreach ($entry in $entries) {
      try {
        $entryAttributes = [IO.File]::GetAttributes($entry)
      } catch [IO.DirectoryNotFoundException] {
        continue
      } catch [IO.FileNotFoundException] {
        continue
      }
      if ($entryAttributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Cleanup found a reparse point; artifacts were retained: $entry"
      }
      if ($entryAttributes -band [IO.FileAttributes]::Directory) {
        $pending.Push($entry)
      } else {
        try {
          [IO.File]::SetAttributes($entry, [IO.FileAttributes]::Normal)
          [IO.File]::Delete($entry)
        } catch [IO.DirectoryNotFoundException] {
          continue
        } catch [IO.FileNotFoundException] {
          continue
        }
      }
    }
  }
  for ($index = $directories.Count - 1; $index -ge 0; $index--) {
    $directory = $directories[$index]
    try {
      [IO.File]::SetAttributes($directory, [IO.FileAttributes]::Directory)
      [IO.Directory]::Delete($directory, $false)
    } catch [IO.DirectoryNotFoundException] {
      continue
    } catch [IO.FileNotFoundException] {
      continue
    }
  }
  if (Test-Path -LiteralPath $fullPath) {
    throw "Cleanup did not remove: $fullPath"
  }
}
