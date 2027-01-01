# PC link — a small MCP server on this Windows PC, one line to start it.
#
#   PowerShell:  irm https://raw.githubusercontent.com/Coolsbiii/bang-mod-builds/main/pc.ps1 | iex
#
# It listens on 127.0.0.1, puts a free https tunnel in front (Windows' own
# OpenSSH client through pinggy.io or localhost.run; cloudflared is only the
# fallback), then prints the MCP URL (/mcp/<token>), copies it, and posts it
# to the ntfy topic so the chat picks it up by itself. Keep the window open;
# Ctrl+C stops the server and the tunnel.
#
# Transport: streamable HTTP + JSON-RPC 2.0 (initialize, tools/list,
# tools/call, ping, batches, SSE answer when the client asks for event-stream
# only). Nothing listens on a public port: the tunnel dials out.
#
# Tools: shell, read_file, write_file, list_dir, screenshot, mouse, type_text,
# send_keys, clipboard, open.

param(
  [int]$Port = 0,                          # 0 = let Windows pick a free loopback port
  [int]$TunnelWaitSeconds = 40,            # how long a tunnel may take to print its URL
  [switch]$NoTunnel,                       # loopback only (local checks / CI)
  [switch]$SelfTest,                       # run the JSON-RPC checks and exit
  [string]$Token = '',                     # fixed path token (default: random per run)
  [string]$Topic = 'coolsbiii-bangmod-pc'  # ntfy topic the link is published to
)

$ErrorActionPreference = 'Stop'
$CloudflaredUrl = 'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe'
$MaxBody = 4MB                     # JSON-RPC bodies only; screenshots go out, not in
$MaxOut = 60000                    # chars of stdout kept per shell call
$MaxErr = 20000                    # chars of stderr kept per shell call
$ShotMaxWidth = 1440               # screenshot scaled down to at most this wide
$ListMax = 800                     # directory entries returned
$Version = '2.2.1'

# --- json -------------------------------------------------------------------
Add-Type -AssemblyName System.Web.Extensions
$script:Ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
# A 1080p JPEG screenshot is > 2 MB base64 and the default cap is 2 MB.
$script:Ser.MaxJsonLength = 64MB
# $script:Token is the -Token param (script scope is one variable space); main
# fills it with a random token when the caller left it empty. Do not clear it
# here: that would wipe a fixed -Token passed for local checks.

# Raw Win32 mouse so clicks reach games and non-.NET windows too.
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class FmMouse {
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, int data, UIntPtr extra);
}
"@

function New-Token {
  $b = New-Object byte[] 16
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  return (($b | ForEach-Object { $_.ToString('x2') }) -join '')
}

# --- shell ------------------------------------------------------------------
# One job runs in a fresh runspace inside a warm powershell.exe worker. Spawning
# a process per call cost ~600-850 ms on the bench PC (measured 2027-01-01:
# 604 ms empty, 853 ms with output); a cold runspace in a warm process is
# ~130 ms and a warm one ~35 ms. The worker keeps the isolation: no variables
# are shared between calls, `exit` only closes that runspace, and a timeout
# kills the worker which the next call replaces.
$script:Worker = $null

$script:WorkerScript = @'
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Environment]::CurrentDirectory = $env:USERPROFILE
$inS = [Console]::In
$outS = [Console]::Out
while ($true) {
  $line = $inS.ReadLine()
  if ($null -eq $line) { break }
  if ($line.Length -eq 0) { continue }
  $res = $null
  try {
    # Strip anything that is not base64: the parent's stdin writer emits a BOM
    # when its console codepage is UTF-8 (the GitHub Windows runner does).
    $clean = $line -replace '[^A-Za-z0-9+/=]', ''
    $req = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($clean)) | ConvertFrom-Json
    $cmd = [string]$req.cmd
    $cwd = [string]$req.cwd
    $ms = [int]$req.timeout * 1000
    $code = '$ProgressPreference = "SilentlyContinue"; '
    if ($cwd -and (Test-Path -LiteralPath $cwd)) {
      $code += "Set-Location -LiteralPath '" + ($cwd -replace "'", "''") + "'; "
    } else {
      # The spawn-per-call version ran every command with the profile as its
      # working directory; keep that default for relative paths.
      $code += 'Set-Location -LiteralPath $env:USERPROFILE; '
    }
    $code += $cmd
    $ps = [powershell]::Create()
    $null = $ps.AddScript($code)
    $rs = $ps.BeginInvoke()
    if (-not $rs.AsyncWaitHandle.WaitOne($ms)) {
      try { $ps.Stop() } catch { }
      $res = @{ code = 124; out = ''; err = '' }
    } else {
      $outText = ''
      $errText = ''
      try {
        $o = $ps.EndInvoke($rs)
        if ($o -and $o.Count -gt 0) { $outText = ($o | Out-String -Width 200).TrimEnd() }
      } catch {
        $errText = [string]$_.Exception.Message
      }
      foreach ($e in @($ps.Streams.Error)) { if ($errText) { $errText += "`n" }; $errText += [string]$e }
      $exit = 0
      if ($errText -and -not $outText -and $ps.HadErrors) { $exit = 1 }
      $lc = $ps.Runspace.SessionStateProxy.GetVariable('LASTEXITCODE')
      if ($null -ne $lc) { $exit = [int]$lc }
      $res = @{ code = $exit; out = $outText; err = $errText }
    }
    try { $ps.Dispose() } catch { }
  } catch {
    $res = @{ code = 1; out = ''; err = [string]$_.Exception.Message }
  }
  $json = $res | ConvertTo-Json -Compress
  $outS.WriteLine([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
  $outS.Flush()
}
'@

function Get-ShellWorker {
  if ($script:Worker -and -not $script:Worker.HasExited) { return $script:Worker }
  if ($script:Worker) { try { $script:Worker.Dispose() } catch { }; $script:Worker = $null }
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = 'powershell.exe'
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script:WorkerScript))
  $psi.Arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc"
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
  $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
  $p = New-Object System.Diagnostics.Process
  $p.StartInfo = $psi
  if (-not $p.Start()) { return $null }
  # Drain stderr so a chatty worker can never block on a full pipe.
  $null = $p.StandardError.ReadToEndAsync()
  $script:Worker = $p
  return $p
}

function Invoke-Ps([string]$cmd, [int]$timeout, [string]$cwd) {
  $req = @{ cmd = $cmd; timeout = $timeout; cwd = [string]$cwd } | ConvertTo-Json -Compress
  $line = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($req))
  for ($attempt = 0; $attempt -lt 2; $attempt++) {
    $p = Get-ShellWorker
    if (-not $p) { return @{ Code = 1; Out = ''; Err = 'could not start the shell worker' } }
    try {
      # Raw ASCII bytes: a StreamWriter would emit a BOM when the console
      # codepage is UTF-8, which breaks the base64 line.
      $bytes = [Text.Encoding]::ASCII.GetBytes($line + "`n")
      $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
      $p.StandardInput.BaseStream.Flush()
      $task = $p.StandardOutput.ReadLineAsync()
      # The worker enforces the command timeout itself; this wait is the backstop.
      if (-not $task.Wait(($timeout + 5) * 1000)) {
        try { $p.Kill() } catch { }
        $script:Worker = $null
        return @{ Code = 124; Out = ''; Err = '' }
      }
      $b64 = $task.Result
      if ($null -eq $b64) { throw 'shell worker closed' }
      $r = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64)) | ConvertFrom-Json
      $out = [string]$r.out
      $err = [string]$r.err
      if ($out.Length -gt $MaxOut) { $out = $out.Substring(0, $MaxOut) + "`n[truncated]" }
      if ($err.Length -gt $MaxErr) { $err = $err.Substring(0, $MaxErr) + "`n[truncated]" }
      return @{ Code = [int]$r.code; Out = $out; Err = $err }
    } catch {
      try { if (-not $p.HasExited) { $p.Kill() } } catch { }
      $script:Worker = $null
      if ($attempt -eq 1) { return @{ Code = 1; Out = ''; Err = "shell worker failed: $($_.Exception.Message)" } }
    }
  }
  return @{ Code = 1; Out = ''; Err = 'shell worker failed' }
}

function Tool-Shell($a) {
  $cmd = [string]$a['command']
  if (-not $cmd.Trim()) { throw 'command is empty' }
  $timeout = 60
  if ($a['timeout_seconds']) { $timeout = [int]$a['timeout_seconds'] }
  if ($timeout -lt 1) { $timeout = 1 } elseif ($timeout -gt 600) { $timeout = 600 }
  $r = Invoke-Ps $cmd $timeout ([string]$a['cwd'])
  $txt = "exit: $($r.Code)"
  if ($r.Out) { $txt += "`n--- stdout ---`n$($r.Out)" }
  if ($r.Err) { $txt += "`n--- stderr ---`n$($r.Err)" }
  return @{ content = @(@{ type = 'text'; text = $txt }) }
}

# --- files ------------------------------------------------------------------
function Tool-ReadFile($a) {
  $p = [string]$a['path']
  if (-not $p) { throw 'path is required' }
  if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "no such file: $p" }
  $max = 60000
  if ($a['max_chars']) { $max = [Math]::Min(200000, [Math]::Max(100, [int]$a['max_chars'])) }
  $full = (Resolve-Path -LiteralPath $p).Path
  $fs = [IO.File]::OpenRead($full)
  try {
    $size = $fs.Length
    $buf = New-Object byte[] $max
    $n = $fs.Read($buf, 0, $max)
  } finally { $fs.Close() }
  $txt = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
  if ($size -gt $n) { $txt += "`n[truncated: $n of $size bytes]" }
  return @{ content = @(@{ type = 'text'; text = $txt }) }
}

function Tool-WriteFile($a) {
  $p = [string]$a['path']
  if (-not $p) { throw 'path is required' }
  $txt = [string]$a['content']
  # Relative paths resolve against the server's working directory.
  $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p)
  $dir = Split-Path -Parent $full
  if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    $null = New-Item -ItemType Directory -Force -Path $dir
  }
  if ($a['append']) {
    [IO.File]::AppendAllText($full, $txt, [Text.UTF8Encoding]::new($false))
  } else {
    [IO.File]::WriteAllText($full, $txt, [Text.UTF8Encoding]::new($false))
  }
  $len = (Get-Item -LiteralPath $full).Length
  return @{ content = @(@{ type = 'text'; text = "wrote $len bytes to $full" }) }
}

function Tool-ListDir($a) {
  $p = [string]$a['path']
  if (-not $p) { $p = $env:USERPROFILE }
  if (-not (Test-Path -LiteralPath $p)) { throw "no such path: $p" }
  $gci = @{ LiteralPath = $p; Force = $true }
  if ($a['recursive']) { $gci['Recurse'] = $true; $gci['Depth'] = 3 }
  $items = @(Get-ChildItem @gci |
    Sort-Object @{ Expression = { -not $_.PSIsContainer } }, FullName | Select-Object -First $ListMax)
  $base = (Resolve-Path -LiteralPath $p).Path
  $lines = foreach ($i in $items) {
    $rel = $i.FullName.Substring($base.Length).TrimStart('\')
    if ($i.PSIsContainer) { "dir        $rel\" }
    else { '{0,10}  {1}' -f $i.Length, $rel }
  }
  if ($items.Count -ge $ListMax) { $lines += "[first $ListMax entries]" }
  return @{ content = @(@{ type = 'text'; text = ($lines -join "`n") }) }
}

# --- screen -----------------------------------------------------------------
function Tool-Screenshot($a) {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $maxW = $ShotMaxWidth
  if ($a['width']) { $maxW = [Math]::Min(2560, [Math]::Max(320, [int]$a['width'])) }
  $tmp = Join-Path $env:TEMP ('fm-shot-' + [guid]::NewGuid().ToString('n') + '.jpg')
  $full = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($full)
  try {
    $g.CopyFromScreen($b.X, $b.Y, 0, 0, (New-Object System.Drawing.Size $b.Width, $b.Height))
  } finally { $g.Dispose() }
  $outW = $b.Width; $outH = $b.Height
  if ($b.Width -gt $maxW) {
    $outW = $maxW
    $outH = [int]($b.Height * ($maxW / $b.Width))
    $small = New-Object System.Drawing.Bitmap $outW, $outH
    $g2 = [System.Drawing.Graphics]::FromImage($small)
    try {
      $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $g2.DrawImage($full, 0, 0, $outW, $outH)
    } finally { $g2.Dispose(); $full.Dispose() }
    $full = $small
  }
  try { $full.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Jpeg) }
  finally { $full.Dispose() }
  $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($tmp))
  Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
  return @{ content = @(
    @{ type = 'image'; mimeType = 'image/jpeg'; data = $b64 },
    @{ type = 'text'; text = "screen $($b.Width)x$($b.Height) -> ${outW}x${outH} jpeg" }
  ) }
}

# --- input ------------------------------------------------------------------
function Tool-Mouse($a) {
  $act = [string]$a['action']
  if ($a.ContainsKey('x') -and $a.ContainsKey('y')) {
    $null = [FmMouse]::SetCursorPos([int]$a['x'], [int]$a['y'])
    Start-Sleep -Milliseconds 60
  }
  $zero = [UIntPtr]::Zero
  switch ($act) {
    'move'   { }
    'click'  { [FmMouse]::mouse_event(2, 0, 0, 0, $zero); Start-Sleep -Milliseconds 40
               [FmMouse]::mouse_event(4, 0, 0, 0, $zero) }
    'double' { for ($i = 0; $i -lt 2; $i++) {
                 [FmMouse]::mouse_event(2, 0, 0, 0, $zero); Start-Sleep -Milliseconds 30
                 [FmMouse]::mouse_event(4, 0, 0, 0, $zero); Start-Sleep -Milliseconds 60 } }
    'right'  { [FmMouse]::mouse_event(8, 0, 0, 0, $zero); Start-Sleep -Milliseconds 40
               [FmMouse]::mouse_event(16, 0, 0, 0, $zero) }
    'scroll' { $amount = 3
               if ($a['amount']) { $amount = [Math]::Max(-25, [Math]::Min(25, [int]$a['amount'])) }
               # One wheel notch is 120 units; positive scrolls up.
               [FmMouse]::mouse_event(0x0800, 0, 0, ($amount * 120), $zero) }
    default  { throw "unknown mouse action: $act (move, click, double, right, scroll)" }
  }
  return @{ content = @(@{ type = 'text'; text = "mouse $act ok" }) }
}

function Tool-TypeText($a) {
  $t = [string]$a['text']
  if (-not $t) { throw 'text is required' }
  # Clipboard + Ctrl+V: reaches every app, unicode included, no key-layout games.
  Set-Clipboard -Value $t
  Start-Sleep -Milliseconds 120
  $sh = New-Object -ComObject WScript.Shell
  $sh.SendKeys('^v')
  return @{ content = @(@{ type = 'text'; text = "typed $($t.Length) chars into the focused window" }) }
}

function Tool-SendKeys($a) {
  $keys = [string]$a['keys']
  if (-not $keys) { throw 'keys is required' }
  $sh = New-Object -ComObject WScript.Shell
  $sh.SendKeys($keys)
  return @{ content = @(@{ type = 'text'; text = "sent keys: $keys" }) }
}

# --- misc -------------------------------------------------------------------
function Tool-Clipboard($a) {
  if ([string]$a['action'] -eq 'set') {
    Set-Clipboard -Value ([string]$a['text'])
    return @{ content = @(@{ type = 'text'; text = 'clipboard set' }) }
  }
  $t = [string](Get-Clipboard -Raw)
  return @{ content = @(@{ type = 'text'; text = $t }) }
}

function Tool-Open($a) {
  $t = [string]$a['target']
  if (-not $t) { throw 'target is required' }
  # URL, file or folder: whatever Explorer would open for it.
  Start-Process $t
  return @{ content = @(@{ type = 'text'; text = "opened $t" }) }
}

$script:Tools = @(
  @{ name = 'shell'
     description = 'Run a PowerShell script on the Windows PC. Returns exit code, stdout and stderr. Working directory defaults to the user profile. Output is capped; use timeout_seconds for long downloads/builds (default 60, max 600). This is the do-anything tool: files, downloads, processes, registry, anything.'
     inputSchema = @{ type = 'object'; properties = @{
         command = @{ type = 'string'; description = 'PowerShell script to run' }
         timeout_seconds = @{ type = 'integer'; description = 'Kill it after this many seconds (default 60, max 600)' }
         cwd = @{ type = 'string'; description = 'Working directory (default %USERPROFILE%)' }
       }; required = @('command') } },
  @{ name = 'read_file'
     description = 'Read a text file from the PC as UTF-8. Capped at max_chars bytes.'
     inputSchema = @{ type = 'object'; properties = @{
         path = @{ type = 'string'; description = 'File path' }
         max_chars = @{ type = 'integer'; description = 'Bytes to read (default 60000, max 200000)' }
       }; required = @('path') } },
  @{ name = 'write_file'
     description = 'Write a text file on the PC as UTF-8 (no BOM), creating parent folders. Overwrites unless append is true.'
     inputSchema = @{ type = 'object'; properties = @{
         path = @{ type = 'string'; description = 'File path' }
         content = @{ type = 'string'; description = 'Full file contents (or text to append)' }
         append = @{ type = 'boolean'; description = 'Append instead of overwrite (default false)' }
       }; required = @('path', 'content') } },
  @{ name = 'list_dir'
     description = 'List a folder on the PC: directories first, then files with sizes. First 800 entries. recursive=true walks up to 3 levels deep.'
     inputSchema = @{ type = 'object'; properties = @{
         path = @{ type = 'string'; description = 'Folder path (default %USERPROFILE%)' }
         recursive = @{ type = 'boolean'; description = 'Walk subfolders, 3 levels (default false)' }
       }; required = @() } },
  @{ name = 'screenshot'
     description = 'Capture the PC primary screen as a JPEG image. Fails when the desktop is locked.'
     inputSchema = @{ type = 'object'; properties = @{
         width = @{ type = 'integer'; description = 'Max image width in pixels (default 1440, max 2560)' }
       }; required = @() } },
  @{ name = 'mouse'
     description = 'Control the mouse. action move|click|double|right|scroll. Pass x and y (screen pixels) first to position the cursor; scroll uses amount (-25..25, positive is up).'
     inputSchema = @{ type = 'object'; properties = @{
         action = @{ type = 'string'; description = 'move, click, double, right or scroll' }
         x = @{ type = 'integer'; description = 'Screen x in pixels (optional)' }
         y = @{ type = 'integer'; description = 'Screen y in pixels (optional)' }
         amount = @{ type = 'integer'; description = 'Scroll notches, -25..25 (positive up)' }
       }; required = @('action') } },
  @{ name = 'type_text'
     description = 'Type text into whatever window has focus on the PC, via clipboard + Ctrl+V. Handles any unicode.'
     inputSchema = @{ type = 'object'; properties = @{
         text = @{ type = 'string'; description = 'Text to type' }
       }; required = @('text') } },
  @{ name = 'send_keys'
     description = 'Send keystrokes to the focused window using SendKeys syntax: ^ ctrl, % alt, + shift, {ENTER}, {TAB}, {F4}, {ESC}, %{F4}, etc.'
     inputSchema = @{ type = 'object'; properties = @{
         keys = @{ type = 'string'; description = 'SendKeys string, e.g. {ENTER} or %{F4}' }
       }; required = @('keys') } },
  @{ name = 'clipboard'
     description = 'Read or set the Windows clipboard text. action=get (default) returns it, action=set replaces it with text.'
     inputSchema = @{ type = 'object'; properties = @{
         action = @{ type = 'string'; description = 'get or set' }
         text = @{ type = 'string'; description = 'Text to put on the clipboard when action=set' }
       }; required = @() } },
  @{ name = 'open'
     description = 'Open a URL, file or folder on the PC with its default app (browser, Explorer, the game...).'
     inputSchema = @{ type = 'object'; properties = @{
         target = @{ type = 'string'; description = 'URL or path' }
       }; required = @('target') } }
)

# --- mcp (JSON-RPC 2.0 over streamable HTTP) ---------------------------------
function Handle-One($m) {
  if (-not ($m -is [System.Collections.IDictionary])) {
    return @{ jsonrpc = '2.0'; id = $null; error = @{ code = -32700; message = 'parse error' } }
  }
  $method = [string]$m['method']
  $id = $m['id']
  $hasId = $m.ContainsKey('id')
  $params = $m['params']
  try {
    switch ($method) {
      'initialize' {
        # Echo the client's protocol version: only base features are used.
        $pv = '2025-03-26'
        if ($params -and $params['protocolVersion']) { $pv = [string]$params['protocolVersion'] }
        return @{ jsonrpc = '2.0'; id = $id; result = @{
            protocolVersion = $pv
            capabilities = @{ tools = @{} }
            serverInfo = @{ name = 'pc-link'; version = $Version }
            instructions = 'Tools on a Windows PC: shell is the do-anything one; the rest are shortcuts for screen, mouse, keyboard and clipboard.' } }
      }
      'notifications/initialized' { return $null }
      'ping' { if ($hasId) { return @{ jsonrpc = '2.0'; id = $id; result = @{} } } return $null }
      'tools/list' { return @{ jsonrpc = '2.0'; id = $id; result = @{ tools = $script:Tools } } }
      'tools/call' {
        $name = [string]$params['name']
        $a = @{}
        if ($params -and $params['arguments']) { $a = $params['arguments'] }
        try {
          switch ($name) {
            'shell'      { $res = Tool-Shell $a }
            'read_file'  { $res = Tool-ReadFile $a }
            'write_file' { $res = Tool-WriteFile $a }
            'list_dir'   { $res = Tool-ListDir $a }
            'screenshot' { $res = Tool-Screenshot $a }
            'mouse'      { $res = Tool-Mouse $a }
            'type_text'  { $res = Tool-TypeText $a }
            'send_keys'  { $res = Tool-SendKeys $a }
            'clipboard'  { $res = Tool-Clipboard $a }
            'open'       { $res = Tool-Open $a }
            default      { throw "unknown tool: $name" }
          }
          return @{ jsonrpc = '2.0'; id = $id; result = @{ content = @($res.content); isError = $false } }
        } catch {
          return @{ jsonrpc = '2.0'; id = $id; result = @{
              content = @(@{ type = 'text'; text = [string]$_.Exception.Message }); isError = $true } }
        }
      }
      default {
        if ($hasId) { return @{ jsonrpc = '2.0'; id = $id; error = @{ code = -32601; message = "unknown method: $method" } } }
        return $null
      }
    }
  } catch {
    if ($hasId) { return @{ jsonrpc = '2.0'; id = $id; error = @{ code = -32603; message = [string]$_.Exception.Message } } }
    return $null
  }
}

function Handle-Rpc($msg) {
  # A JSON array is a 2025-03-26 batch; notifications inside it have no id.
  if ($msg -is [System.Collections.IList] -and -not ($msg -is [System.Collections.IDictionary])) {
    $out = New-Object System.Collections.ArrayList
    foreach ($m in $msg) {
      $r = Handle-One $m
      if ($null -ne $r) { $null = $out.Add($r) }
    }
    if ($out.Count -eq 0) { return $null }
    return $out
  }
  return Handle-One $msg
}

# --- http -------------------------------------------------------------------
function Read-Request($stream) {
  # Chunked read: one Read() per 4 KB instead of one per header byte (a header
  # is several hundred bytes, each byte-at-a-time Read is a socket call).
  $chunk = New-Object byte[] 4096
  $buf = New-Object byte[] 16384
  $total = 0
  $end = -1
  while ($end -lt 0 -and $total -lt 16384) {
    $n = $stream.Read($chunk, 0, $chunk.Length)
    if ($n -lt 1) { return $null }
    # Header + first body chunk must fit the 16 KB header buffer; refuse more.
    if ($total + $n -gt 16384) { return $null }
    [Array]::Copy($chunk, 0, $buf, $total, $n)
    $from = [Math]::Max(0, $total - 3)
    $total += $n
    for ($i = $from; $i -le $total - 4; $i++) {
      if ($buf[$i] -eq 13 -and $buf[$i + 1] -eq 10 -and $buf[$i + 2] -eq 13 -and $buf[$i + 3] -eq 10) {
        $end = $i + 4
        break
      }
    }
  }
  if ($end -lt 0) { return $null }
  $lines = [Text.Encoding]::ASCII.GetString($buf, 0, $end) -split "`r`n"
  $first = $lines[0] -split ' '
  if ($first.Count -lt 2) { return $null }
  $headers = @{}
  for ($i = 1; $i -lt $lines.Count; $i++) {
    $ln = $lines[$i]
    $k = $ln.IndexOf(':')
    if ($k -gt 0) { $headers[$ln.Substring(0, $k).Trim().ToLower()] = $ln.Substring($k + 1).Trim() }
  }
  $len = 0
  if ($headers.ContainsKey('content-length')) { [void][int]::TryParse($headers['content-length'], [ref]$len) }
  if ($len -lt 0 -or $len -gt $MaxBody) { return $null }
  $body = New-Object byte[] $len
  $got = 0
  $left = $total - $end
  if ($left -gt 0) {
    $got = [Math]::Min($left, $len)
    [Array]::Copy($buf, $end, $body, 0, $got)
  }
  while ($got -lt $len) {
    $n = $stream.Read($body, $got, $len - $got)
    if ($n -lt 1) { return $null }
    $got += $n
  }
  return @{ Method = $first[0].ToUpper(); Path = $first[1]; Headers = $headers; Body = $body }
}

function Send-Response($stream, [int]$code, [string]$ctype, [byte[]]$body, [string]$extra = '') {
  $reasons = @{ 200 = 'OK'; 202 = 'Accepted'; 400 = 'Bad Request'; 404 = 'Not Found';
                405 = 'Method Not Allowed'; 413 = 'Payload Too Large' }
  $reason = $reasons[$code]
  if (-not $reason) { $reason = 'OK' }
  $head = "HTTP/1.1 $code $reason`r`nContent-Type: $ctype`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n$extra`r`n"
  $hb = [Text.Encoding]::ASCII.GetBytes($head)
  $stream.Write($hb, 0, $hb.Length)
  if ($body.Length -gt 0) { $stream.Write($body, 0, $body.Length) }
  $stream.Flush()
}

function Handle-Client($client) {
  $client.ReceiveTimeout = 15000
  $client.SendTimeout = 30000
  $stream = $client.GetStream()
  $req = Read-Request $stream
  if (-not $req) { return }
  # The token lives in the path: a bare tunnel URL answers like any other host.
  $path = ($req.Path -replace '\?.*$', '').TrimEnd('/')
  if ($path -ne "/mcp/$($script:Token)") {
    Send-Response $stream 404 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('not found'))
    return
  }
  if ($req.Method -ne 'POST') {
    # No server-initiated SSE stream; the spec has clients fall back to POST.
    Send-Response $stream 405 'text/plain; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('POST json-rpc here')) "Allow: POST`r`n"
    return
  }
  $reply = $null
  try {
    $text = [Text.Encoding]::UTF8.GetString($req.Body)
    if ($text.Trim()) { $reply = Handle-Rpc $script:Ser.DeserializeObject($text) }
  } catch {
    $reply = @{ jsonrpc = '2.0'; id = $null; error = @{ code = -32700; message = [string]$_.Exception.Message } }
  }
  if ($null -eq $reply) {
    Send-Response $stream 202 'text/plain; charset=utf-8' ([byte[]]@())
    return
  }
  $json = $script:Ser.Serialize($reply)
  $accept = [string]$req.Headers['accept']
  if ($accept -like '*text/event-stream*' -and $accept -notlike '*application/json*') {
    # A client that only speaks SSE gets one message event and the stream closes.
    $body = [Text.Encoding]::UTF8.GetBytes("event: message`ndata: $json`n`n")
    Send-Response $stream 200 'text/event-stream' $body "Cache-Control: no-store`r`n"
  } else {
    Send-Response $stream 200 'application/json' ([Text.Encoding]::UTF8.GetBytes($json))
  }
}

# --- tunnel -----------------------------------------------------------------
# Free tunnels that need nothing installed: Windows 10/11 ships the OpenSSH
# client, so pinggy.io and localhost.run hand out an https URL with one ssh
# call. cloudflared is the fallback (downloaded once) when ssh is missing or
# both services refuse.
$script:TunnelProc = $null
$script:TunnelKind = ''

function Read-TunnelUrl([string]$path, [string]$pattern, $proc, [int]$waitSec) {
  $deadline = (Get-Date).AddSeconds($waitSec)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 500
    if ($proc -and $proc.HasExited) { break }
    foreach ($f in @($path, "$path.err")) {
      $raw = Get-Content -Raw -LiteralPath $f -ErrorAction SilentlyContinue
      if ($raw) {
        $m = [regex]::Match($raw, $pattern)
        if ($m.Success) { return $m.Value }
      }
    }
  }
  return ''
}

function Start-SshTunnel([int]$localPort, [int]$waitSec) {
  $ssh = Get-Command ssh.exe -ErrorAction SilentlyContinue
  if (-not $ssh) { return $null }
  $known = Join-Path $env:TEMP 'pc-link-knownhosts'
  $common = @('-o','StrictHostKeyChecking=no','-o',"UserKnownHostsFile=$known",'-o','ConnectTimeout=10','-o','ServerAliveInterval=30')
  $attempts = @(
    @{ Name = 'pinggy'; Args = $common + @('-p','443','-R0:127.0.0.1:' + $localPort,'a.pinggy.io') },
    @{ Name = 'localhost.run'; Args = $common + @('-R','80:127.0.0.1:' + $localPort,'nokey@localhost.run') }
  )
  $i = 0
  foreach ($a in $attempts) {
    $i++
    $out = Join-Path $env:TEMP "pc-link-ssh-$i.log"
    Remove-Item -LiteralPath $out, "$out.err" -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $ssh.Source -ArgumentList $a.Args -WindowStyle Hidden -PassThru `
      -RedirectStandardOutput $out -RedirectStandardError "$out.err"
    $url = Read-TunnelUrl $out 'https://[a-z0-9.-]+\.(?:pinggy\.link|lhr\.life|localhost\.run)' $p $waitSec
    if ($url) {
      $script:TunnelProc = $p
      $script:TunnelKind = $a.Name
      return $url
    }
    if ($p -and -not $p.HasExited) { try { $p.Kill() } catch { } }
  }
  return $null
}

function Start-CloudflaredTunnel([int]$localPort, [int]$waitSec, [string]$cfExe) {
  if (-not (Test-Path -LiteralPath $cfExe)) {
    Write-Host 'Downloading cloudflared (once, ~35 MB)...'
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cfExe)
    Invoke-WebRequest -UseBasicParsing -Uri $CloudflaredUrl -OutFile $cfExe
  }
  # Redirect to files, not pipes: cloudflared logs every request and a full pipe
  # would stall it while this single thread is busy answering.
  $cfLog = Join-Path $env:TEMP 'pc-link-cloudflared.log'
  $cfOut = Join-Path $env:TEMP 'pc-link-cloudflared.out'
  Remove-Item -LiteralPath $cfLog, $cfOut -ErrorAction SilentlyContinue
  $p = Start-Process -FilePath $cfExe -WindowStyle Hidden -PassThru `
    -ArgumentList @('tunnel', '--url', "http://127.0.0.1:$localPort", '--no-autoupdate') `
    -RedirectStandardError $cfLog -RedirectStandardOutput $cfOut
  $url = Read-TunnelUrl $cfLog 'https://[a-z0-9-]+\.trycloudflare\.com' $p $waitSec
  if ($url) {
    $script:TunnelProc = $p
    $script:TunnelKind = 'cloudflared'
    return $url
  }
  if ($p -and -not $p.HasExited) { try { $p.Kill() } catch { } }
  return $null
}

# Set-Clipboard loads Windows Forms and can block in a service session (CI);
# a real desktop has a Console session name, so only then is it called.
function Set-ClipboardSafe([string]$text) {
  try {
    if ($env:SESSIONNAME -and $env:SESSIONNAME -notlike 'Services*') { Set-Clipboard -Value $text }
  } catch { }
}

# --- main -------------------------------------------------------------------
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
if (-not $Token) { $Token = New-Token }
$script:Token = $Token

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
$port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port

if ($SelfTest) {
  # Local check used by CI: the JSON-RPC half answers without a tunnel.
  $r1 = Handle-One ($script:Ser.DeserializeObject('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}'))
  if ($r1.result.serverInfo.name -ne 'pc-link') { Write-Host 'self-test failed: initialize'; exit 1 }
  $r2 = Handle-One ($script:Ser.DeserializeObject('{"jsonrpc":"2.0","id":2,"method":"tools/list"}'))
  if (-not (@($r2.result.tools) | Where-Object { $_.name -eq 'shell' })) { Write-Host 'self-test failed: tools/list'; exit 1 }
  $r3 = Handle-One ($script:Ser.DeserializeObject('{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"shell","arguments":{"command":"Write-Output pc-link-ok"}}}'))
  $txt = [string]$r3.result.content[0].text
  if ($txt -notmatch 'pc-link-ok') { Write-Host "self-test failed: shell -> $txt"; exit 1 }
  $listener.Stop()
  Write-Host 'self-test ok: initialize + tools/list + shell'
  exit 0
}

$url = ''
if ($NoTunnel) {
  $url = "http://127.0.0.1:$port"
  $script:TunnelKind = 'none'
} else {
  $url = Start-SshTunnel $port $TunnelWaitSeconds
  if (-not $url) {
    $cfDir = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'FreeMilk' } else { $env:TEMP }
    $url = Start-CloudflaredTunnel $port $TunnelWaitSeconds (Join-Path $cfDir 'cloudflared.exe')
  }
}
if (-not $url) {
  $listener.Stop()
  Write-Host 'No tunnel came up (ssh and cloudflared both failed).'
  return
}

$mcpUrl = "$url/mcp/$($script:Token)"
$urlDir = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'FreeMilk' } else { $env:TEMP }
$urlFile = Join-Path $urlDir 'pc-url.txt'
try {
  $null = New-Item -ItemType Directory -Force -Path $urlDir
  Set-Content -LiteralPath $urlFile -Value $mcpUrl -Encoding ASCII
} catch { }

# Tell the chat where the link is: a POST to a public ntfy topic the agent reads.
if (-not $NoTunnel -and $Topic) {
  try {
    Invoke-RestMethod -Method Post -Uri "https://ntfy.sh/$Topic" -Body $mcpUrl -TimeoutSec 10 | Out-Null
  } catch { Write-Host "(ntfy publish failed: $($_.Exception.Message))" }
}

Write-Host ''
Write-Host "PC link is up via $($script:TunnelKind). MCP URL:"
Write-Host "  $mcpUrl"
Write-Host "(also on the clipboard and in $urlFile; the chat reads the topic '$Topic' by itself)"
Write-Host "Tools: $((($script:Tools | ForEach-Object { $_.name }) -join ', '))"
Write-Host 'Keep this window open. Ctrl+C stops the server and the tunnel.'
Set-ClipboardSafe $mcpUrl

try {
  while ($true) {
    $client = $listener.AcceptTcpClient()
    try { Handle-Client $client } catch { } finally { $client.Close() }
  }
} finally {
  # Ordered teardown: stop accepting, then take the tunnel down with us.
  $listener.Stop()
  if ($script:TunnelProc -and -not $script:TunnelProc.HasExited) { try { $script:TunnelProc.Kill() } catch { } }
}
