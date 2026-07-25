# PSLogger

PSLogger is a small PowerShell logging module for scripts and modules that need
consistent console and optional file logging without a large dependency tree.

It keeps the implementation intentionally compact:

- `PSLogger.psm1`
- `PSLogger.psd1`
- `README.md`

## Features

- Console logging enabled by default
- Optional append-only UTF-8 file logging
- Log levels: `Trace`, `Debug`, `Information`, `Success`, `Warning`, `Error`, `Fatal`
- Friendly aliases: `Info` for `Information`, `Warn` for `Warning`
- Timestamped log lines
- Colored console output
- Automatic caller detection
- Optional nested scopes
- `Measure-Log` helper for timed operations
- Comment-based help for all public functions
- No external runtime dependencies

## Install

Copy the `PSLogger` folder into one of your PowerShell module paths.

```powershell
$env:PSModulePath -split [System.IO.Path]::PathSeparator
```

For local development, import it directly from the manifest:

```powershell
Import-Module .\PSLogger.psd1 -Force
```

## Quick Start

```powershell
Import-Module .\PSLogger.psd1 -Force

Set-LogConfiguration `
    -MinimumLevel Information `
    -LogFile .\logs\etl.log

Write-Log 'Import started'
Write-Log 'Connected to Snowflake' -Level Success
Write-Log 'Loading customer rows' -Level Debug
Write-Log 'Duplicate customer found' -Level Warning
Write-Log 'Connection failed' -Level Error
```

Console output is filtered by `MinimumLevel`. File output records every entry
when `-LogFile` is configured, including `Trace` and `Debug`.

Example log line:

```text
2026-07-25 20:15:41.281 [INFO   ] [Import-CustomerData] Import started
```

## Configuration

```powershell
Set-LogConfiguration -MinimumLevel Warning
Set-LogConfiguration -LogFile .\logs\script.log
Set-LogConfiguration -ClearLogFile
Set-LogConfiguration -NoConsole
Set-LogConfiguration -Console
Set-LogConfiguration -NoColor
Set-LogConfiguration -Color
Set-LogConfiguration -NoCaller
Set-LogConfiguration -IncludeCaller
Set-LogConfiguration -NoScope
Set-LogConfiguration -IncludeScope
```

Inspect the active configuration:

```powershell
Get-LogConfiguration
```

## Scopes

Scopes are optional labels that help group related log entries.

```powershell
Push-LogScope 'Snowflake'
Write-Log 'Connecting'

Push-LogScope 'Warehouse'
Write-Log 'Switching warehouse'

Pop-LogScope
Pop-LogScope
```

Output:

```text
2026-07-25 20:17:14.881 [INFO   ] [Snowflake] Connecting
2026-07-25 20:17:15.102 [INFO   ] [Snowflake/Warehouse] Switching warehouse
```

## Measure Operations

```powershell
Measure-Log 'Import customers' {
    Import-Csv .\customers.csv
}
```

On success:

```text
2026-07-25 20:19:12.001 [INFO   ] Import customers started.
2026-07-25 20:19:14.219 [SUCCESS] Import customers completed in 00:00:02.2184721.
```

On failure, PSLogger writes an error log entry and rethrows the original error.

## Error Logging

Pass an `ErrorRecord` from a catch block:

```powershell
try {
    Invoke-SomethingRisky
}
catch {
    Write-Log $_ -Level Error
}
```

## Structured Details

For simple key-value details, use `-Data`:

```powershell
Write-Log 'Loaded customers' -Data @{
    Rows = 15234
    Table = 'CUSTOMERS'
}
```

Output:

```text
2026-07-25 20:22:41.008 [INFO   ] Loaded customers (Rows=15234 Table=CUSTOMERS)
```

