Set-StrictMode -Version Latest

$script:PSLoggerLevelOrder = @{
    Trace       = 0
    Debug       = 1
    Information = 2
    Success     = 3
    Warning     = 4
    Error       = 5
    Fatal       = 6
}

$script:PSLoggerConfiguration = [ordered]@{
    MinimumLevel   = 'Information'
    Console        = $true
    LogFile        = $null
    TimestampFormat = 'yyyy-MM-dd HH:mm:ss.fff'
    IncludeCaller  = $true
    IncludeScope   = $true
    UseColor       = $true
}

$script:PSLoggerScopes = [System.Collections.Generic.List[string]]::new()
$script:PSLoggerSyncRoot = New-Object object

function Invoke-PSLoggerLocked {
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock
    )

    [System.Threading.Monitor]::Enter($script:PSLoggerSyncRoot)
    try {
        & $ScriptBlock
    }
    finally {
        [System.Threading.Monitor]::Exit($script:PSLoggerSyncRoot)
    }
}

function Resolve-PSLoggerLevel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Level
    )

    switch ($Level.ToLowerInvariant()) {
        'trace'       { 'Trace'; break }
        'debug'       { 'Debug'; break }
        'information' { 'Information'; break }
        'info'        { 'Information'; break }
        'success'     { 'Success'; break }
        'warning'     { 'Warning'; break }
        'warn'        { 'Warning'; break }
        'error'       { 'Error'; break }
        'fatal'       { 'Fatal'; break }
        default       { throw "Unknown log level '$Level'." }
    }
}

function Get-PSLoggerLevelLabel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Level
    )

    $label = if ($Level -eq 'Information') { 'INFO' } else { $Level.ToUpperInvariant() }
    $label.PadRight(7)
}

function Test-PSLoggerLevelEnabled {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Level
    )

    $minimumLevel = $script:PSLoggerConfiguration['MinimumLevel']
    $script:PSLoggerLevelOrder[$Level] -ge $script:PSLoggerLevelOrder[$minimumLevel]
}

function Get-PSLoggerColor {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Level
    )

    switch ($Level) {
        'Trace'       { 'DarkGray' }
        'Debug'       { 'Cyan' }
        'Information' { 'White' }
        'Success'     { 'Green' }
        'Warning'     { 'Yellow' }
        'Error'       { 'Red' }
        'Fatal'       { 'Magenta' }
        default       { 'White' }
    }
}

function Get-PSLoggerCaller {
    $internalCommands = @(
        'Get-PSLoggerCaller',
        'New-PSLoggerEntry',
        'Write-Log',
        'Write-PSLoggerConsole',
        'Write-PSLoggerFile',
        'Measure-Log',
        'Invoke-PSLoggerLocked',
        'Resolve-PSLoggerLevel',
        'Test-PSLoggerLevelEnabled',
        'Get-PSLoggerScope',
        'Format-PSLoggerData',
        'Format-PSLoggerMessage'
    )

    foreach ($frame in Get-PSCallStack) {
        if ([string]::IsNullOrWhiteSpace($frame.Command)) {
            continue
        }

        if ($internalCommands -contains $frame.Command) {
            continue
        }

        if ($frame.Command -eq '<ScriptBlock>') {
            continue
        }

        return $frame.Command
    }

    return $null
}

function Get-PSLoggerScope {
    Invoke-PSLoggerLocked {
        if ($script:PSLoggerScopes.Count -eq 0) {
            $null
        }
        else {
            ($script:PSLoggerScopes.ToArray() -join '/')
        }
    }
}

function Format-PSLoggerData {
    param(
        [hashtable]$Data
    )

    if ($null -eq $Data -or $Data.Count -eq 0) {
        return $null
    }

    $parts = foreach ($key in ($Data.Keys | Sort-Object)) {
        $value = $Data[$key]

        if ($null -eq $value) {
            "$key=null"
            continue
        }

        if ($value -is [array]) {
            "$key=$($value -join ',')"
            continue
        }

        "$key=$value"
    }

    $parts -join ' '
}

function Format-PSLoggerMessage {
    param(
        [AllowNull()]
        [object]$Message
    )

    if ($null -eq $Message) {
        return ''
    }

    if ($Message -is [System.Management.Automation.ErrorRecord]) {
        $details = [System.Collections.Generic.List[string]]::new()

        if ($Message.Exception -and $Message.Exception.Message) {
            $details.Add($Message.Exception.Message)
        }
        else {
            $details.Add($Message.ToString())
        }

        if ($Message.InvocationInfo) {
            $location = @()

            if (-not [string]::IsNullOrWhiteSpace($Message.InvocationInfo.ScriptName)) {
                $location += $Message.InvocationInfo.ScriptName
            }

            if ($Message.InvocationInfo.ScriptLineNumber -gt 0) {
                $location += "line $($Message.InvocationInfo.ScriptLineNumber)"
            }

            if ($location.Count -gt 0) {
                $details.Add("at $($location -join ', ')")
            }
        }

        return ($details -join ' ')
    }

    return [string]$Message
}

function New-PSLoggerEntry {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Message,

        [Parameter(Mandatory = $true)]
        [string]$Level,

        [string]$Caller,

        [hashtable]$Data
    )

    $timestamp = Get-Date
    $scope = Get-PSLoggerScope
    $messageText = Format-PSLoggerMessage -Message $Message
    $dataText = Format-PSLoggerData -Data $Data

    if (-not [string]::IsNullOrWhiteSpace($dataText)) {
        $messageText = "$messageText ($dataText)"
    }

    if ([string]::IsNullOrWhiteSpace($Caller) -and $script:PSLoggerConfiguration['IncludeCaller']) {
        $Caller = Get-PSLoggerCaller
    }

    $lineParts = [System.Collections.Generic.List[string]]::new()
    $lineParts.Add($timestamp.ToString($script:PSLoggerConfiguration['TimestampFormat']))
    $lineParts.Add("[$(Get-PSLoggerLevelLabel -Level $Level)]")

    if ($script:PSLoggerConfiguration['IncludeScope'] -and -not [string]::IsNullOrWhiteSpace($scope)) {
        $lineParts.Add("[$scope]")
    }

    if ($script:PSLoggerConfiguration['IncludeCaller'] -and -not [string]::IsNullOrWhiteSpace($Caller)) {
        $lineParts.Add("[$Caller]")
    }

    $text = "$($lineParts -join ' ') $messageText"

    [pscustomobject]@{
        Timestamp = $timestamp
        Level     = $Level
        Scope     = $scope
        Caller    = $Caller
        Message   = $messageText
        Data      = $Data
        Text      = $text
    }
}

function Write-PSLoggerConsole {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Entry
    )

    if ($script:PSLoggerConfiguration['UseColor']) {
        Write-Host $Entry.Text -ForegroundColor (Get-PSLoggerColor -Level $Entry.Level)
        return
    }

    Write-Host $Entry.Text
}

function Write-PSLoggerFile {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Entry
    )

    $logFile = $script:PSLoggerConfiguration['LogFile']
    if ([string]::IsNullOrWhiteSpace($logFile)) {
        return
    }

    Invoke-PSLoggerLocked {
        try {
            $parent = Split-Path -Path $logFile -Parent
            if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent)) {
                New-Item -Path $parent -ItemType Directory -Force | Out-Null
            }

            Add-Content -LiteralPath $logFile -Value $Entry.Text -Encoding UTF8
        }
        catch {
            Write-Warning "Cannot append to log file '$logFile': $_"
        }
    }
}

function Resolve-PSLoggerPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}

function Get-LogConfiguration {
<#
.SYNOPSIS
Gets the current PSLogger configuration.

.DESCRIPTION
Returns the module-level logging configuration used by Write-Log. MinimumLevel
controls console output. When LogFile is configured, file logging receives every
entry regardless of the console minimum level.

.EXAMPLE
Get-LogConfiguration

Shows the current logging configuration.
#>
    [CmdletBinding()]
    param()

    Invoke-PSLoggerLocked {
        [pscustomobject]@{
            MinimumLevel    = $script:PSLoggerConfiguration['MinimumLevel']
            Console         = [bool]$script:PSLoggerConfiguration['Console']
            LogFile         = $script:PSLoggerConfiguration['LogFile']
            TimestampFormat = $script:PSLoggerConfiguration['TimestampFormat']
            IncludeCaller   = [bool]$script:PSLoggerConfiguration['IncludeCaller']
            IncludeScope    = [bool]$script:PSLoggerConfiguration['IncludeScope']
            UseColor        = [bool]$script:PSLoggerConfiguration['UseColor']
            ScopeDepth      = $script:PSLoggerScopes.Count
            Scopes          = $script:PSLoggerScopes.ToArray()
        }
    }
}

function Set-LogConfiguration {
<#
.SYNOPSIS
Configures PSLogger output behavior.

.DESCRIPTION
Sets module-level logging options. Console logging is enabled by default and is
filtered by MinimumLevel. File logging is optional and records every entry when
LogFile is configured.

.PARAMETER MinimumLevel
Minimum level displayed in the console. Accepts Trace, Debug, Information, Info,
Success, Warning, Warn, Error, and Fatal.

.PARAMETER LogFile
Optional file path for append-only UTF-8 log output. Parent directories are
created automatically.

.PARAMETER ClearLogFile
Disables file logging.

.PARAMETER Console
Enables console logging.

.PARAMETER NoConsole
Disables console logging.

.PARAMETER Color
Enables colored console output.

.PARAMETER NoColor
Disables colored console output.

.PARAMETER IncludeCaller
Includes the detected caller name in log lines.

.PARAMETER NoCaller
Omits caller names from log lines.

.PARAMETER IncludeScope
Includes active scopes in log lines.

.PARAMETER NoScope
Omits active scopes from log lines.

.PARAMETER TimestampFormat
.NET date and time format used in log lines.

.PARAMETER PassThru
Returns the updated configuration.

.EXAMPLE
Set-LogConfiguration -MinimumLevel Information -LogFile .\logs\etl.log

Shows Information and above in the console and writes all entries to the log file.

.EXAMPLE
Set-LogConfiguration -MinimumLevel Warning -NoColor

Shows Warning, Error, and Fatal messages in the console without color.

.EXAMPLE
Set-LogConfiguration -NoConsole -LogFile .\logs\quiet.log

Disables console output and writes all log entries to a file.
#>
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('Trace', 'Debug', 'Information', 'Info', 'Success', 'Warning', 'Warn', 'Error', 'Fatal')]
        [string]$MinimumLevel,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$LogFile,

        [Parameter()]
        [switch]$ClearLogFile,

        [Parameter()]
        [switch]$Console,

        [Parameter()]
        [switch]$NoConsole,

        [Parameter()]
        [switch]$Color,

        [Parameter()]
        [switch]$NoColor,

        [Parameter()]
        [switch]$IncludeCaller,

        [Parameter()]
        [switch]$NoCaller,

        [Parameter()]
        [switch]$IncludeScope,

        [Parameter()]
        [switch]$NoScope,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$TimestampFormat,

        [Parameter()]
        [switch]$PassThru
    )

    if ($Console -and $NoConsole) {
        throw 'Use either -Console or -NoConsole, not both.'
    }

    if ($Color -and $NoColor) {
        throw 'Use either -Color or -NoColor, not both.'
    }

    if ($IncludeCaller -and $NoCaller) {
        throw 'Use either -IncludeCaller or -NoCaller, not both.'
    }

    if ($IncludeScope -and $NoScope) {
        throw 'Use either -IncludeScope or -NoScope, not both.'
    }

    if ($ClearLogFile -and $PSBoundParameters.ContainsKey('LogFile')) {
        throw 'Use either -LogFile or -ClearLogFile, not both.'
    }

    $hasMinimumLevel = $PSBoundParameters.ContainsKey('MinimumLevel')
    $hasLogFile = $PSBoundParameters.ContainsKey('LogFile')
    $hasTimestampFormat = $PSBoundParameters.ContainsKey('TimestampFormat')
    $resolvedMinimumLevel = $null
    $resolvedLogFile = $null

    if ($hasMinimumLevel) {
        $resolvedMinimumLevel = Resolve-PSLoggerLevel -Level $MinimumLevel
    }

    if ($hasLogFile) {
        $resolvedLogFile = Resolve-PSLoggerPath -Path $LogFile
    }

    Invoke-PSLoggerLocked {
        if ($hasMinimumLevel) {
            $script:PSLoggerConfiguration['MinimumLevel'] = $resolvedMinimumLevel
        }

        if ($hasLogFile) {
            $script:PSLoggerConfiguration['LogFile'] = $resolvedLogFile
        }

        if ($ClearLogFile) {
            $script:PSLoggerConfiguration['LogFile'] = $null
        }

        if ($Console) {
            $script:PSLoggerConfiguration['Console'] = $true
        }

        if ($NoConsole) {
            $script:PSLoggerConfiguration['Console'] = $false
        }

        if ($Color) {
            $script:PSLoggerConfiguration['UseColor'] = $true
        }

        if ($NoColor) {
            $script:PSLoggerConfiguration['UseColor'] = $false
        }

        if ($IncludeCaller) {
            $script:PSLoggerConfiguration['IncludeCaller'] = $true
        }

        if ($NoCaller) {
            $script:PSLoggerConfiguration['IncludeCaller'] = $false
        }

        if ($IncludeScope) {
            $script:PSLoggerConfiguration['IncludeScope'] = $true
        }

        if ($NoScope) {
            $script:PSLoggerConfiguration['IncludeScope'] = $false
        }

        if ($hasTimestampFormat) {
            $script:PSLoggerConfiguration['TimestampFormat'] = $TimestampFormat
        }
    }

    if ($PassThru) {
        Get-LogConfiguration
    }
}

function Write-Log {
<#
.SYNOPSIS
Writes a timestamped PSLogger entry.

.DESCRIPTION
Writes a log entry to the configured console and file sinks. Console output is
filtered by MinimumLevel. File output, when configured, receives every entry.

.PARAMETER Message
Message text or ErrorRecord to log. ErrorRecord values are expanded into a
readable error message with location details when available.

.PARAMETER Level
Severity level. Accepts Trace, Debug, Information, Info, Success, Warning, Warn,
Error, and Fatal. The default is Information.

.PARAMETER Caller
Optional caller or component name. When omitted, PSLogger tries to detect the
calling command automatically.

.PARAMETER Data
Optional key-value details appended to the message as text.

.EXAMPLE
Write-Log 'Import started'

Writes an Information entry.

.EXAMPLE
Write-Log 'Connected to Snowflake' -Level Success

Writes a Success entry.

.EXAMPLE
Write-Log $_ -Level Error

Writes an Error entry from a catch block.

.EXAMPLE
Write-Log 'Loaded customers' -Data @{ Rows = 15234; Table = 'CUSTOMERS' }

Writes an entry with simple structured details appended to the message.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [AllowNull()]
        [object]$Message,

        [Parameter()]
        [ValidateSet('Trace', 'Debug', 'Information', 'Info', 'Success', 'Warning', 'Warn', 'Error', 'Fatal')]
        [string]$Level = 'Information',

        [Parameter()]
        [string]$Caller,

        [Parameter()]
        [hashtable]$Data
    )

    process {
        $resolvedLevel = Resolve-PSLoggerLevel -Level $Level
        $entry = New-PSLoggerEntry -Message $Message -Level $resolvedLevel -Caller $Caller -Data $Data

        if ($script:PSLoggerConfiguration['Console'] -and (Test-PSLoggerLevelEnabled -Level $resolvedLevel)) {
            Write-PSLoggerConsole -Entry $entry
        }

        Write-PSLoggerFile -Entry $entry
    }
}

function Push-LogScope {
<#
.SYNOPSIS
Adds a scope to subsequent log entries.

.DESCRIPTION
Pushes a scope name onto the module-level scope stack. Active scopes are shown as
a slash-delimited path in log output when IncludeScope is enabled.

.PARAMETER Name
Scope name to add.

.EXAMPLE
Push-LogScope 'Snowflake'
Write-Log 'Connecting'
Pop-LogScope

Writes a scoped log entry.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    Invoke-PSLoggerLocked {
        $script:PSLoggerScopes.Add($Name)
    }
}

function Pop-LogScope {
<#
.SYNOPSIS
Removes and returns the current log scope.

.DESCRIPTION
Pops the most recent scope from the module-level scope stack. Returns $null when
there is no active scope.

.EXAMPLE
$scope = Pop-LogScope

Removes the current scope.
#>
    [CmdletBinding()]
    param()

    Invoke-PSLoggerLocked {
        if ($script:PSLoggerScopes.Count -eq 0) {
            $null
        }
        else {
            $index = $script:PSLoggerScopes.Count - 1
            $scope = $script:PSLoggerScopes[$index]
            $script:PSLoggerScopes.RemoveAt($index)
            $scope
        }
    }
}

function Measure-Log {
<#
.SYNOPSIS
Measures a script block and logs its duration.

.DESCRIPTION
Runs a script block, logs an optional start message, and logs either completion
or failure with elapsed time. Output from the script block is passed through.
Exceptions are logged and rethrown.

.PARAMETER Message
Name or description of the measured operation.

.PARAMETER ScriptBlock
Script block to execute.

.PARAMETER Level
Level used for the start message. The default is Information.

.PARAMETER SuccessLevel
Level used for the completion message. The default is Success.

.PARAMETER ErrorLevel
Level used for the failure message. The default is Error.

.PARAMETER NoStartMessage
Suppresses the start message.

.EXAMPLE
Measure-Log 'Import customers' {
    Import-Csv .\customers.csv
}

Logs the duration of the import and passes through Import-Csv output.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [Parameter(Mandatory = $true, Position = 1)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [ValidateSet('Trace', 'Debug', 'Information', 'Info', 'Success', 'Warning', 'Warn', 'Error', 'Fatal')]
        [string]$Level = 'Information',

        [Parameter()]
        [ValidateSet('Trace', 'Debug', 'Information', 'Info', 'Success', 'Warning', 'Warn', 'Error', 'Fatal')]
        [string]$SuccessLevel = 'Success',

        [Parameter()]
        [ValidateSet('Trace', 'Debug', 'Information', 'Info', 'Success', 'Warning', 'Warn', 'Error', 'Fatal')]
        [string]$ErrorLevel = 'Error',

        [Parameter()]
        [switch]$NoStartMessage
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $succeeded = $false

    if (-not $NoStartMessage) {
        Write-Log "$Message started." -Level $Level
    }

    try {
        & $ScriptBlock
        $succeeded = $true
    }
    catch {
        Write-Log "$Message failed after $($stopwatch.Elapsed.ToString()). $_" -Level $ErrorLevel
        throw
    }
    finally {
        $stopwatch.Stop()

        if ($succeeded) {
            Write-Log "$Message completed in $($stopwatch.Elapsed.ToString())." -Level $SuccessLevel
        }
    }
}

Export-ModuleMember -Function @(
    'Get-LogConfiguration',
    'Set-LogConfiguration',
    'Write-Log',
    'Push-LogScope',
    'Pop-LogScope',
    'Measure-Log'
)
